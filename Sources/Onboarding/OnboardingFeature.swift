import Analytics
import AppDependencies
import ComposableArchitecture
import CreatureSimulation
import Foundation
import Models
import SharedUI
import SwiftUI
import TankBackground
#if canImport(UIKit)
import UIKit
#endif

@Reducer
public struct OnboardingFeature {

    public init() {}

    public enum Step: Int, Hashable, CaseIterable, Sendable {
        case concept, surface, depth, healthKit, notifications
    }

    public struct OnboardingResult: Hashable, Sendable {
        public let healthKitGranted: Bool
        public let notificationsGranted: Bool

        public init(healthKitGranted: Bool, notificationsGranted: Bool) {
            self.healthKitGranted = healthKitGranted
            self.notificationsGranted = notificationsGranted
        }
    }

    @ObservableState
    public struct State: Hashable {
        var step: Step
        /// Whether a control moved `step`, as opposed to a swipe on the pager.
        ///
        /// **The only thing that can tell the two apart.** Every deliberate exit from a
        /// permission screen - connect, continue, skip - sets `step` from the reducer, and
        /// the view's `onChange` then reports the arrival; a swipe changes the binding
        /// directly and reports an arrival that is byte-identical. So the stream could not
        /// distinguish them, and a swipe past the HealthKit screen emitted *nothing at all*:
        /// no prompt, no resolve, no skip. A device log went `step_viewed { health_kit }` →
        /// `step_viewed { notifications }` with no event between, which left
        /// `onboarding_health_kit_prompted` - the denominator for `resolved` - blind to the
        /// people who never saw Apple's sheet, and `onboarding_completed
        /// { healthKitGranted: false }` indistinguishable from a decline.
        ///
        /// Inferring it from event ordering instead was tried, back when the analytics
        /// reducer's ordering held only within one action and a genuine skip could land
        /// after the arrival it caused. Ordering now holds across actions, but this flag is
        /// still the reliable signal: the inference needs every exit event known by name
        /// and delivered, and the flag needs neither (see `continueTapped`'s analytics).
        ///
        /// Set by `setStep` and cleared by the arrival that reads it, so it describes the
        /// change currently being reported and nothing else.
        var stepChangedByControl: Bool = false
        var healthKitConnected: Bool
        /// True when Health access is already decided but steps still aren't readable (i.e. the
        /// Connect sheet won't show — denied, or the rare granted-but-no-data case). Drives the
        /// "Open Health" CTA instead of a Connect button that would silently no-op. Detected on
        /// the appear/foreground probe (Apple hides read-auth, so it can't be read directly —
        /// `requestStatusForAuthorization` reports whether the sheet would appear).
        var healthKitAccessBlocked: Bool
        /// Three-valued so the notifications screen can pick the right CTA: `.notDetermined`
        /// → "Allow" (prompt), `.denied` → "Open Settings" (the system won't re-show the
        /// prompt once denied), `.authorized` → "already on" confirmation.
        var notificationsStatus: NotificationAuthorization
        var isRequestingPermission: Bool
        var errorAlert: ErrorAlert.State
        /// Set when a Health request threw, so dismissing the resulting alert advances to
        /// notifications. The advance is deferred rather than immediate because the alert has
        /// to be read against the screen the tap happened on: advancing first put it over the
        /// *notifications* screen, so the backdrop and page dots changed behind the modal and
        /// the user never saw the transition they were being told about.
        var advancesAfterErrorAlert: Bool
        /// Shows a close button so the user can dismiss the tour without completing it. True only
        /// in the Settings → Replay context; false on first launch, where onboarding gates app
        /// entry and must be run through (there's deliberately no escape hatch).
        let showsCloseButton: Bool

        public init(showsCloseButton: Bool = false) {
            self.step = .concept
            self.healthKitConnected = false
            self.healthKitAccessBlocked = false
            self.notificationsStatus = .notDetermined
            self.isRequestingPermission = false
            self.errorAlert = ErrorAlert.State()
            self.advancesAfterErrorAlert = false
            self.showsCloseButton = showsCloseButton
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        /// Re-probe permission status — sent when the app returns to the foreground, so a
        /// user who enabled notifications in iOS Settings sees the screen update on return.
        case refreshPermissionStatus
        /// Result of a permission probe — seeds `healthKitConnected` / `healthKitAccessBlocked`
        /// / `notificationsStatus` so a replayed tour reflects already-granted (or denied) access.
        case permissionStatusResolved(
            healthKitConnected: Bool,
            healthBlocked: Bool,
            notifications: NotificationAuthorization
        )
        /// The visible step changed, reported by the view.
        ///
        /// Reported from the view rather than derived in the reducer because the step moves
        /// five different ways - three buttons, an auto-advance when the Health sheet
        /// resolves, and a plain swipe on the pager, which touches no reducer case at all.
        /// One `onChange` catches every one of them; enumerating them would miss the swipe,
        /// which is exactly what the old tap-based tracking missed.
        ///
        /// It carries the step it came FROM as well as the one it arrived at, because the
        /// pager swipes backwards too and an arrival from behind is not a funnel stage. The
        /// view's `onChange` is handed both and used to discard the old one.
        case stepAppeared(from: Step, to: Step)
        /// A creature on a pitch page answered a tap or a double tap, reported by the
        /// page's showcase. It changes no state - the reaction plays in the scene - and
        /// exists so the touch can be counted: whether anyone plays with the creatures
        /// before they have a tank is the question the living pictures raise.
        case pitchCreatureTouched(species: Species, stage: GrowthStage, gesture: CreatureShowcaseView.Gesture)
        case nextTapped
        /// Forward from a permission screen whose access is already granted —
        /// advances (HealthKit → Notifications) or completes (Notifications), with
        /// no system sheet and without the "skip" connotation.
        case continueTapped
        case skipTapped
        case closeTapped
        case connectHealthTapped
        case healthAuthResponse(Result<Bool, Error>)
        /// Health access was previously decided, so `requestAuthorization()` can't re-prompt —
        /// open the Health app (the only place to re-enable; iOS Settings has no Health pane).
        /// Sent from the blocked-state CTA.
        case openHealthSettingsTapped
        case allowNotificationsTapped
        case notificationsAuthResponse(Result<Bool, Error>)
        /// Notifications were previously denied, so `requestAuthorization()` can't re-prompt —
        /// open iOS Settings (the only place to re-enable). Sent from the denied-state CTA.
        case openNotificationSettingsTapped
        case errorAlert(ErrorAlert.Action)
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case completed(OnboardingResult)
        /// The user closed a replayed tour without completing it (only reachable when
        /// `showsCloseButton` is true). The parent dismisses; no result is produced.
        case dismissed
    }

    @Dependency(\.healthKitService)     var healthKitService
    @Dependency(\.notificationsService) var notificationsService
    @Dependency(\.openURL)              var openURL

    /// Which way the pager moved to reach a step. Raw values are the analytics strings.
    private enum StepDirection: String {
        case forward, back
    }

    /// What moved the pager to reach a step. Raw values are the analytics strings.
    ///
    /// `control` is any of the deliberate exits - Next, Continue, Allow, Not now, or a
    /// permission resolving - all of which set `step` from the reducer. `swipe` is the
    /// pager's own gesture, which reports an otherwise identical arrival and, on a
    /// permission screen, means Apple's sheet was never presented.
    private enum StepArrival: String {
        case control, swipe
    }

    /// Builds every onboarding event, so `is_replay` is stamped in ONE place rather than at
    /// each of the fifteen call sites below - and so an event added later gets it by writing
    /// the same line as its neighbours rather than by remembering.
    ///
    /// The tour runs twice from one install: on first launch, and again whenever the user
    /// taps Settings then Replay. Both emitted an identical stream, so `onboarding_completed`
    /// could exceed installs, a replaying user was counted twice at every funnel stage, and
    /// the completion's permission booleans read as onboarding's own outcome when a replay
    /// only reports whatever the app holds by then. A device log from 2026-09-04 has the
    /// whole failure in one session: the first run completed with
    /// `notifications_granted: false`, the user then granted notifications from the water
    /// REMINDERS sheet, and the replay completed with `true` - crediting onboarding with a
    /// permission it never asked for.
    ///
    /// `showsCloseButton` is the marker rather than a second flag because it already IS this
    /// distinction: the close button exists only in the replay context, since first-launch
    /// onboarding gates app entry and deliberately has no escape hatch.
    private static func event(
        _ id: AnalyticsEventId,
        state: State,
        _ properties: [AnalyticsParameterId: AnalyticsValue] = [:]
    ) -> AnalyticsCommand {
        var properties = properties
        properties[.isReplay] = .bool(state.showsCloseButton)
        return .track(.init(id: id, properties: properties))
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(\.errorAlert, action: \.errorAlert) { ErrorAlert() }

        Reduce { state, action in
            switch action {

            case .binding:
                return .none

            case .onLoad, .refreshPermissionStatus:
                // Seed/refresh permission status so a *replayed* tour (Settings → Replay)
                // shows an "already connected / on" confirmation, and a denied user sees the
                // "Open Settings" route, instead of a misleading Connect / Allow CTA. On a
                // clean first launch both reads are not-granted, so the action buttons render
                // as expected. `.refreshPermissionStatus` (on foreground) re-reads so a user
                // who just enabled notifications in iOS Settings sees the screen update on
                // return. Steps use the readable-steps probe (Apple hides read-auth status);
                // notifications use the three-valued authorization status.
                //
                // The steps probe stays a Bool here, unlike HealthSync's, Settings' and Stats'.
                // Those can read while the device is locked, where Health's store cannot be
                // opened and a failed read means nothing. This one serves a tour someone is
                // looking at, so the device is unlocked, and if a tour's view ever did load
                // out of sight, the re-read on its first activation replaces the answer.
                return .run { [healthKitService, notificationsService] send in
                    async let stepsReadableTask = healthKitService.hasReadableSteps()
                    async let healthRequestStatusTask = healthKitService.requestStatusForAuthorization()
                    async let notificationsTask = notificationsService.authorizationStatus()
                    let stepsReadable = await stepsReadableTask
                    let healthRequestStatus = await healthRequestStatusTask
                    // Blocked = the sheet won't show AND steps still aren't readable. `.shouldRequest`
                    // (never asked) keeps the Connect button; readable steps mean we're connected.
                    let healthBlocked = !stepsReadable && healthRequestStatus == .unnecessary
                    await send(.permissionStatusResolved(
                        healthKitConnected: stepsReadable,
                        healthBlocked: healthBlocked,
                        notifications: await notificationsTask
                    ))
                }

            case let .permissionStatusResolved(healthKitConnected, healthBlocked, notifications):
                // HealthKit: only upgrade false → true (never downgrade a grant the user just
                // completed in-session). Blocked only applies while not connected — a readable
                // grant clears it. Notifications: take the latest read — this is also the
                // foreground-refresh path, where a denied → authorized transition must apply.
                state.healthKitConnected = state.healthKitConnected || healthKitConnected
                state.healthKitAccessBlocked = state.healthKitConnected ? false : healthBlocked
                state.notificationsStatus = notifications
                return .none

            case .pitchCreatureTouched:
                return .none

            case .stepAppeared:
                // Cleared by the arrival that reports it, so the flag always describes the
                // change on screen right now. A swipe sets nothing, so it reads false here,
                // which is exactly the reading the event wants.
                state.stepChangedByControl = false
                return .none

            case .nextTapped:
                switch state.step {
                case .concept, .surface, .depth:
                    state.advanceStep()
                case .healthKit, .notifications:
                    break
                }
                return .none

            case .continueTapped:
                // Reached only from a permission screen that's already granted —
                // advance like a forward step, never the system sheet or a skip.
                switch state.step {
                case .healthKit:
                    state.setStep(.notifications)
                    return .none
                case .notifications:
                    return .send(.delegate(.completed(state.makeResult())))
                case .concept, .surface, .depth:
                    return .none
                }

            case .skipTapped:
                switch state.step {
                case .healthKit:
                    state.setStep(.notifications)
                    return .none
                case .notifications:
                    return .send(.delegate(.completed(state.makeResult())))
                default:
                    return .none
                }

            case .closeTapped:
                return .send(.delegate(.dismissed))

            case .connectHealthTapped:
                guard !state.isRequestingPermission else { return .none }
                state.isRequestingPermission = true
                return .run { [healthKitService] send in
                    await send(.healthAuthResponse(Result {
                        // Present/refresh the system sheet (may throw), then report
                        // "connected" from whether STEPS are actually readable —
                        // the core-mechanic permission. Water-write is an
                        // independent toggle and is NOT the connection signal: a
                        // user can grant Steps, deny Water, and Health is still
                        // usable. This mirrors how HealthSyncFeature arms the step
                        // observer and how SettingsFeature resolves the Health row —
                        // each permission resolved separately, never water as a
                        // proxy for steps.
                        _ = try await healthKitService.requestAuthorization()
                        return await healthKitService.hasReadableSteps()
                    }))
                }

            case .healthAuthResponse(.success(let granted)):
                state.isRequestingPermission = false
                state.healthKitConnected = granted
                state.setStep(.notifications)
                return .none

            case .healthAuthResponse(.failure):
                // Hold the user here, show the alert, and advance when they dismiss it.
                //
                // A decline is not a failure - it returns normally and arrives as
                // `.success(false)`. So everything reaching this branch is a request that
                // could not be completed at all, and the common shape is that Apple's sheet
                // never presented: Health restricted by MDM or Screen Time on a managed
                // device, or the out-of-process sheet dying. There is then nothing on screen
                // to decline, and tapping again returns the same failure.
                //
                // So the flow must not stop here. This is the one step with no skip
                // affordance, which made it a dead end rather than a prompt: App Review hit
                // exactly that, tapping Continue six times against a
                // `_UIViewServiceHostSessionErrorDomain` failure and never reaching the app.
                //
                // The advance is deferred to the alert's dismissal rather than done now.
                // Doing both at once is what shipped first and it read wrong: the alert
                // explaining the failure appeared over the *notifications* screen, so the
                // backdrop and page dots changed behind the modal and the transition the
                // alert was announcing happened where nobody could see it. Acknowledging the
                // message is also the more honest trigger - the user moves on when they have
                // read why, not while they are still reading it.
                //
                // This does not weaken the review rule the missing skip exists to satisfy.
                // That rule governs the *pre-request* message - the app must put the user in
                // front of Apple's own sheet instead of gating access behind its own copy -
                // and by the time this branch runs the request has already been made. It is
                // the same post-request reasoning the access-blocked recovery state below
                // uses to justify its "Not now".
                //
                // Health stays reachable afterwards: `healthKitConnected` is left false so
                // the result reports it ungranted, Settings surfaces the Apple Health row,
                // and HealthSync's launch probe picks up a grant made later in the Health app
                // without ever re-prompting. The alert says so rather than offering a retry
                // that would fail identically.
                state.isRequestingPermission = false
                state.advancesAfterErrorAlert = true
                return .send(.errorAlert(.show(
                    title: OnboardingFeature.errorTitle,
                    message: OnboardingFeature.healthKitErrorMessage
                )))

            case .errorAlert(.alert(.presented(.ok))), .errorAlert(.alert(.dismiss)):
                // The deferred half of the branch above. Guarded on the flag rather than on
                // the current step, so an error alert raised anywhere else in the flow - the
                // notifications failure, or anything added later - dismisses without moving
                // the user. `ErrorAlert` has already cleared its own alert state by the time
                // this runs; all that is left is the step the dismissal owes.
                guard state.advancesAfterErrorAlert else { return .none }
                state.advancesAfterErrorAlert = false
                state.setStep(.notifications)
                return .none

            case .openHealthSettingsTapped:
                // Access is already decided, so the sheet won't reappear — send the user to the
                // Health app (iOS Settings has no per-app Health pane). The foreground refresh
                // re-checks readability and clears the blocked state if they grant it and return.
                return .run { [openURL] _ in
                    guard let url = URL(string: "x-apple-health://") else { return }
                    _ = await openURL(url)
                }

            case .allowNotificationsTapped:
                guard !state.isRequestingPermission else { return .none }
                state.isRequestingPermission = true
                return .run { [notificationsService] send in
                    await send(.notificationsAuthResponse(Result {
                        try await notificationsService.requestAuthorization()
                    }))
                }

            case .notificationsAuthResponse(.success(let granted)):
                state.isRequestingPermission = false
                // The prompt only shows from `.notDetermined`; the user's answer resolves it
                // to authorized or denied. Either way onboarding completes (declining is a
                // valid choice we never punish the user for), and a later replay reflects it.
                state.notificationsStatus = granted ? .authorized : .denied
                return .send(.delegate(.completed(state.makeResult())))

            case .notificationsAuthResponse(.failure):
                state.isRequestingPermission = false
                return .send(.errorAlert(.show(
                    title: OnboardingFeature.errorTitle,
                    message: OnboardingFeature.notificationsErrorMessage
                )))

            case .openNotificationSettingsTapped:
                // Notifications were denied, so the system won't re-show the prompt — the only
                // way to enable is iOS Settings. Don't complete the tour: the foreground
                // refresh updates the screen if the user flips it on and returns.
                return .run { [openURL] _ in
                    guard let url = URL(string: OnboardingFeature.systemSettingsURLString) else { return }
                    _ = await openURL(url)
                }

            case .errorAlert:
                return .none

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case .onLoad:
                // The screen first, then the step it opened on: the pair is what makes the
                // funnel's first stage countable, and every later stage arrives via
                // `stepAppeared`. A replayed tour can open past `concept`, so this reads the
                // live step rather than assuming the first one.
                //
                // No `direction`: this is the arrival that opens the tour, so there is no
                // previous step for it to have come from. Absent rather than a third value,
                // the way a property whose question does not apply is absent everywhere else
                // - and its count is the `$screen: onboarding` count regardless.
                //
                // The screen cannot carry `is_replay` (a screen command has no payload), so
                // the step view beside it is what makes the funnel's first stage filterable.
                return [
                    .screen(.onboarding),
                    Self.event(.onboardingStepViewed, state: state, [
                        .step: .string(state.step.analyticsName),
                    ]),
                ]

            case let .stepAppeared(from, to):
                // Both steps ride on the action rather than being read from state: this
                // closure runs ahead of the base reducer, and while the binding has already
                // applied the change, passing them makes the event independent of that
                // ordering rather than quietly dependent on it.
                //
                // `direction` is here because the pager swipes backwards as well, and an
                // arrival from behind is not a funnel stage. One replay in the 2026-09-04
                // device log ran notifications, health_kit, depth, surface, depth,
                // health_kit, notifications - so `depth` reported three arrivals and
                // `surface` two, from someone who had already seen every screen. The old
                // step was bound by the view's `onChange` and thrown away, so the answer had
                // always been available.
                //
                // What it does NOT give is a first-arrival count: a user who goes back and
                // comes forward again arrives forward twice, as that same replay did at
                // `depth`. Unique-user funnels are unaffected either way; filtering on
                // `forward` narrows an event-count funnel without making it exact.
                let direction: StepDirection = to.rawValue > from.rawValue ? .forward : .back
                // `via` is what makes a swipe past a permission screen countable at all.
                // Every deliberate exit reports itself - connect, resolve, continue, skip -
                // but a swipe left the screen silently, so `health_kit` could be crossed
                // with Apple's sheet never shown and nothing in the stream to say so. Read
                // pre-base, where the flag still holds whatever moved the step.
                //
                // The pager moves one page at a time, so a forward arrival names the screen
                // that was left: `{ step: notifications, direction: forward, via: swipe }`
                // IS a HealthKit screen crossed without the prompt, and needs no second
                // property to say which step it came from.
                let via: StepArrival = state.stepChangedByControl ? .control : .swipe
                return [Self.event(.onboardingStepViewed, state: state, [
                    .step:      .string(to.analyticsName),
                    .direction: .string(direction.rawValue),
                    .via:       .string(via.rawValue),
                ])]

            case .continueTapped:
                // Advancing past a permission screen that was already granted. Mirrors the
                // skip cases below.
                //
                // These three cover every DELIBERATE exit from a permission step - connect,
                // skip, continue - but not every exit. A swipe on the pager leaves the screen
                // too and emits nothing but the arrival at the next one. A 2026-09-05 replay
                // crossed `health_kit` that way, and a 2026-09-12 first run did it again.
                //
                // The swipe is now reported by the arrival itself, as `via: swipe` on
                // `onboarding_step_viewed` - see `State.stepChangedByControl`, which is the
                // flag this comment used to say was worth adding only if the rate turned out
                // to matter. It did, and the rate was the thing that could not be measured
                // without it.
                //
                // Do NOT try to recover it from event ordering instead. The inference was tried
                // while ordering held only within one action, and a device log caught a
                // genuine skip landing after the arrival it caused. `AnalyticsReducer` now
                // guarantees order across actions as well, so that failure is gone - but the
                // property still beats the inference. Reading a swipe off the stream needs a
                // per-device sequence query that knows every exit event by name, so an exit
                // event added later silently breaks it, and one lost in delivery turns a
                // deliberate exit into a false swipe. A property on the arrival is a plain
                // filter, and neither can happen to it.
                switch state.step {
                case .healthKit:     return [Self.event(.onboardingHealthKitContinued, state: state)]
                case .notifications: return [Self.event(.onboardingNotificationsContinued, state: state)]
                case .concept, .surface, .depth: return []
                }

            case let .pitchCreatureTouched(species, stage, gesture):
                // Two ids rather than a `gesture` property, the way the tank splits
                // `tank_creature_tapped` from `tank_creature_double_tapped`, and the same
                // creature context those carry: the stage as both its id and its index,
                // since ladders differ in length and neither half reads alone.
                let id: AnalyticsEventId = gesture == .doubleTap
                    ? .onboardingCreatureDoubleTapped
                    : .onboardingCreatureTapped
                return [Self.event(id, state: state, [
                    .step:               .string(state.step.analyticsName),
                    .speciesId:          .string(species.id),
                    .creatureStage:      .string(stage.id),
                    .creatureStageIndex: .int(species.growthStages.firstIndex(of: stage) ?? 0),
                ])]

            case .nextTapped:
                return [Self.event(.onboardingNextTapped, state: state, [
                    .step: .string(state.step.analyticsName),
                ])]

            case .connectHealthTapped:
                return [Self.event(.onboardingHealthKitPrompted, state: state)]

            case let .healthAuthResponse(.success(granted)):
                return [Self.event(.onboardingHealthKitResolved, state: state, [
                    .granted: .bool(granted),
                ])]

            case let .healthAuthResponse(.failure(error)):
                // A throw, not a decline - a decline resolves with `granted: false`
                // above. The code is the only thing that says which, so carry it.
                return [Self.event(.onboardingHealthKitFailed, state: state, [
                    .errorCode: .string(HealthAuthorizationFailure.analyticsCode(for: error)),
                ])]

            case .allowNotificationsTapped:
                return [Self.event(.onboardingNotificationsPrompted, state: state)]

            case let .notificationsAuthResponse(.success(granted)):
                return [Self.event(.onboardingNotificationsResolved, state: state, [
                    .granted: .bool(granted),
                ])]

            case .notificationsAuthResponse(.failure):
                return [Self.event(.onboardingNotificationsFailed, state: state)]

            case .skipTapped:
                switch state.step {
                case .healthKit:     return [Self.event(.onboardingHealthKitSkipped, state: state)]
                case .notifications: return [Self.event(.onboardingNotificationsSkipped, state: state)]
                default:             return []
                }

            case .openHealthSettingsTapped:
                return [Self.event(.onboardingHealthKitSettingsOpened, state: state)]

            case .openNotificationSettingsTapped:
                return [Self.event(.onboardingNotificationsSettingsOpened, state: state)]

            case let .delegate(.completed(result)):
                return [Self.event(.onboardingCompleted, state: state, [
                    .healthKitGranted:     .bool(result.healthKitGranted),
                    .notificationsGranted: .bool(result.notificationsGranted),
                ])]

            default:
                return []
            }
        }
    }
}

extension OnboardingFeature.Step {

    /// Stable, snake_case identifier used as the `step` parameter on
    /// `onboarding_*` analytics events. Keep these strings stable across
    /// releases so funnel queries remain comparable over time.
    var analyticsName: String {
        switch self {
        case .concept:       "concept"
        case .surface:       "surface"
        case .depth:         "depth"
        case .healthKit:     "health_kit"
        case .notifications: "notifications"
        }
    }
}

extension OnboardingFeature {

    static let errorTitle = TextState("Onboarding.Error.Title", bundle: .module)
    static let healthKitErrorMessage = TextState("Onboarding.Error.HealthKit", bundle: .module)
    static let notificationsErrorMessage = TextState("Onboarding.Error.Notifications", bundle: .module)

    /// The URL that opens this app's page in iOS Settings — where a user whose
    /// notifications are denied can re-enable them (the system won't re-prompt).
    static var systemSettingsURLString: String {
        #if canImport(UIKit)
        return UIApplication.openSettingsURLString
        #else
        return "app-settings:"
        #endif
    }
}

extension OnboardingFeature.State {

    init(startingOn step: OnboardingFeature.Step) {
        self.init()
        self.step = step
    }

    /// Move to `step` from a control, so the arrival it triggers can say it was not a
    /// swipe.
    ///
    /// Every reducer-driven step change goes through this rather than writing `step`
    /// directly - that is what keeps `stepChangedByControl` honest, since a site that
    /// forgot the flag would report a deliberate exit as a swipe and quietly inflate the
    /// one number this exists to measure.
    mutating func setStep(_ step: OnboardingFeature.Step) {
        stepChangedByControl = true
        self.step = step
    }

    mutating func advanceStep() {
        let allCases = OnboardingFeature.Step.allCases
        guard let currentIndex = allCases.firstIndex(of: step) else { return }
        let nextIndex = allCases.index(after: currentIndex)
        if nextIndex < allCases.endIndex {
            setStep(allCases[nextIndex])
        }
    }

    func makeResult() -> OnboardingFeature.OnboardingResult {
        OnboardingFeature.OnboardingResult(
            healthKitGranted: healthKitConnected,
            notificationsGranted: notificationsStatus == .authorized
        )
    }
}

// MARK: - View

public struct OnboardingView: View {

    @Bindable var store: StoreOf<OnboardingFeature>

    /// Observed here and threaded down as a value - into each page's
    /// `TankBackgroundView` (so the ambient particle layer honors Reduce Motion)
    /// and into every forward CTA's attention pulse (so the ring freezes to a
    /// static rim). Render-side only: the water background and the pulse are both
    /// decorative, so there's no reducer surface for it. Passed rather than read
    /// again downstream because `accessibilityReduceMotion` is a read-only
    /// environment value snapshot tests can't override - the suite renders
    /// ``OnboardingScreenContent`` directly with `true` to freeze the pulse.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(store: StoreOf<OnboardingFeature>) {
        self.store = store
    }

    public var body: some View {
        // Replayed from Settings → wrap in a NavigationStack so the standard toolbar close (X)
        // renders. First-launch onboarding gates app entry, so it stays a plain full-screen pager
        // with no escape hatch.
        if store.showsCloseButton {
            NavigationStack {
                OnboardingScreenContent(store: store, reduceMotion: reduceMotion)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) {
                                store.send(.closeTapped)
                            }
                            .accessibilityIdentifier(AccessibilityID.Onboarding.close)
                        }
                    }
            }
            // Replay sheet on iPad: full-page card. The first-launch root is a
            // full-screen pager (the `else` branch), where this has no effect.
            .presentationSizing(.page)
        } else {
            OnboardingScreenContent(store: store, reduceMotion: reduceMotion)
        }
    }
}

/// The five-page pager itself - extracted from ``OnboardingView`` so snapshot
/// tests can render it with `reduceMotion: true` and still the water behind it
/// (`accessibilityReduceMotion` is read-only, so the suite can't inject it
/// through the environment). The
/// `showsCloseButton` NavigationStack wrapper stays on `OnboardingView`, which is
/// the only thing this doesn't cover - a toolbar item isn't in a content-view
/// capture anyway.
struct OnboardingScreenContent: View {

    @Bindable var store: StoreOf<OnboardingFeature>

    /// Stills the water backdrop's particle layer and its parallax, and calms the
    /// crackle around the roster page's electric eel. Threaded from
    /// ``OnboardingView`` per the codebase's observe-in-view / pass-as-a-value
    /// convention.
    ///
    /// It used to freeze the forward CTAs' attention pulse too. The pulse is gone
    /// from this flow - five screens each ringing their one button read as nagging
    /// rather than guiding - so the backdrop and the eel are what it still governs.
    let reduceMotion: Bool

    /// Moves VoiceOver focus to the current page's title when the step changes, so
    /// advancing the pager announces the new screen instead of leaving focus behind.
    @AccessibilityFocusState private var focusedStep: OnboardingFeature.Step?

    /// Re-probe permission status when the app returns to the foreground, so a user who
    /// enabled notifications in iOS Settings (from the denied-state CTA) sees the screen update.
    @Environment(\.scenePhase) private var scenePhase

    /// Spelled out rather than left to the memberwise init: Swift makes that one
    /// `private` when any stored property is, and the two wrappers above are - so
    /// without this the snapshot suite (a different module) couldn't construct it.
    init(store: StoreOf<OnboardingFeature>, reduceMotion: Bool) {
        self.store = store
        self.reduceMotion = reduceMotion
    }

    var body: some View {
        pager
    }

    /// Forwards a touch on a pitch page's creature into the reducer, which counts it.
    /// The reaction itself has already played in the scene.
    private func creatureGestureHandler(
        _ creature: CreatureShowcaseView.Creature,
        _ gesture: CreatureShowcaseView.Gesture
    ) {
        store.send(.pitchCreatureTouched(species: creature.species, stage: creature.stage, gesture: gesture))
    }

    /// Resolves a bundled journey by id for a page's water background. Pure
    /// bundled data (no I/O, no side effects), so it's read directly rather than
    /// through `@Dependency`.
    private func sceneJourney(_ id: String) -> Journey? {
        BundledJourneyRepository().journey(id: id)
    }

    /// The journey whose scene each onboarding page swims in.
    ///
    /// **`flooded-forest` is the odd one here and it is worth knowing why.** It
    /// is the only page that draws light rays (`.canopy`), and the background
    /// suppresses the far-plane depth blob wherever there are rays — rays and
    /// blobs both say "depth", so stacking them reads busy. So `showsDepthLayer`
    /// below is opted into for all five pages but only lands on four.
    ///
    /// It replaced `river-storm`, which was odd for the opposite reason: a
    /// falling band pins both particle ramps to its own constant, so that page
    /// ignored the `progress: 0` below entirely and showed rain at full pace
    /// through the top third of the screen. Every page now renders the calm
    /// straight-rising field that `progress: 0` describes.
    private func journeyID(for step: OnboardingFeature.Step) -> String {
        switch step {
        case .concept:       BundledJourneyRepository.JourneyID.freshwaterDrift
        case .surface:       BundledJourneyRepository.JourneyID.tropicalReefSwim
        case .depth:         BundledJourneyRepository.JourneyID.floodedForest
        case .healthKit:     BundledJourneyRepository.JourneyID.sunsetReef
        case .notifications: BundledJourneyRepository.JourneyID.deepSeaDescent
        }
    }

    /// The full-screen water background for a page, at `progress: 0` — the
    /// just-started-tank state (steps bar 0/5). Progress drives the particle
    /// "current": at 0 there's NO steps-driven sideways parallax, so the ambient
    /// particles rise slowly and straight up at the same calm speed a
    /// freshly-created tank shows, instead of the fast sideways streaming a
    /// mid-progress (0.6) scene had. `showsDepthLayer: true` (see below) adds the
    /// large soft far-plane "bubble" the live tank draws behind its creature.
    /// Rendered behind the whole `TabView` (not per page) so it bleeds
    /// edge-to-edge under the status bar and home indicator — a `.page` TabView
    /// clips `.ignoresSafeArea()` inside its pages, so a per-page background can't
    /// reach the screen edges.
    @ViewBuilder
    private func pageBackground(for step: OnboardingFeature.Step) -> some View {
        if let journey = sceneJourney(journeyID(for: step)) {
            // `showsDepthLayer` draws the same large soft far-plane "bubble" the
            // live tank renders behind its creature — the tank gets it from its
            // creature scene, which onboarding doesn't mount, so we opt the
            // reusable background into the depth layer here to match. It's opted
            // in for every page, but the background suppresses it on the one
            // page with light rays (depth), where the rays are the scene's
            // signature and the blobs would just read busy.
            TankBackgroundView(
                journey: journey,
                progress: 0,
                reduceMotion: reduceMotion,
                showsDepthLayer: true
            )
        }
    }

    private var pager: some View {
        TabView(selection: $store.step) {
            OnboardingPitchScreen(
                art: .growth,
                reduceMotion: reduceMotion,
                onCreatureGesture: creatureGestureHandler,
                titleKey: "Onboarding.Concept.Title",
                subtitleKey: "Onboarding.Concept.Subtitle",
                primaryKey: "Onboarding.Common.Next",
                primaryID: AccessibilityID.Onboarding.conceptNext,
                step: .concept,
                focusedStep: $focusedStep,
                primaryAction: { store.send(.nextTapped) }
            )
            .tag(OnboardingFeature.Step.concept)

            OnboardingPitchScreen(
                art: .widget,
                reduceMotion: reduceMotion,
                onCreatureGesture: creatureGestureHandler,
                titleKey: "Onboarding.Surface.Title",
                subtitleKey: "Onboarding.Surface.Subtitle",
                primaryKey: "Onboarding.Common.Next",
                primaryID: AccessibilityID.Onboarding.surfaceNext,
                step: .surface,
                focusedStep: $focusedStep,
                primaryAction: { store.send(.nextTapped) }
            )
            .tag(OnboardingFeature.Step.surface)

            OnboardingPitchScreen(
                art: .roster,
                reduceMotion: reduceMotion,
                onCreatureGesture: creatureGestureHandler,
                titleKey: "Onboarding.Depth.Title",
                subtitleKey: "Onboarding.Depth.Subtitle",
                primaryKey: "Onboarding.Common.Next",
                primaryID: AccessibilityID.Onboarding.depthNext,
                step: .depth,
                focusedStep: $focusedStep,
                primaryAction: { store.send(.nextTapped) }
            )
            .tag(OnboardingFeature.Step.depth)

            OnboardingHealthKitScreen(store: store, focusedStep: $focusedStep)
                .tag(OnboardingFeature.Step.healthKit)

            OnboardingNotificationsScreen(store: store, focusedStep: $focusedStep)
                .tag(OnboardingFeature.Step.notifications)
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
        // The water background lives BEHIND the whole pager, keyed to the current
        // page, so it bleeds edge-to-edge (a `.page` TabView clips a per-page
        // `.ignoresSafeArea()`). The pages are transparent, so it shows through;
        // it swaps scene as `store.step` changes.
        .background {
            pageBackground(for: store.step)
                .ignoresSafeArea()
        }
        // Declare the current page's scene so its over-water text adapts: dark
        // in Light mode over the bright pages (concept → freshwater-drift,
        // surface → tropical-reef-swim), white over the dark pages and in Dark
        // mode. Keyed to `store.step` like the background, so it re-tints as the
        // pager swaps scenes.
        .sceneOverlayBackdrop(journeyID: journeyID(for: store.step))
        .accessibilityIdentifier(AccessibilityID.Onboarding.root)
        .onChange(of: store.step) { _, newStep in
            // Move VoiceOver focus to the newly shown screen's title on page change.
            focusedStep = newStep
        }
        // Deliberately a second `onChange` rather than a line in the one above: that one is
        // an accessibility side effect, this one is the funnel's step-arrival signal, and
        // they should be readable (and removable) apart. No `initial: true` - the first
        // arrival rides `.onLoad`, so it lands *after* the screen event rather than before
        // it, which for the Settings replay is the difference between the first step being
        // attributed to `onboarding` or to `settings`.
        .onChange(of: store.step) { oldStep, newStep in
            store.send(.stepAppeared(from: oldStep, to: newStep))
        }
        .onChange(of: scenePhase) { _, newPhase in
            // Returning from iOS Settings (e.g. the user enabled notifications) re-reads
            // permission status so the screen reflects it.
            if newPhase == .active { store.send(.refreshPermissionStatus) }
        }
        .alert($store.scope(\.errorAlert.alert, action: \.errorAlert.alert))
        .onLoad { store.send(.onLoad) }
    }
}

// MARK: - Step subviews

/// Internal rather than private so `OnboardingPitchArtTests` can measure the page with
/// the watch, `watchPage`.
struct OnboardingPitchScreen: View {

    /// A picture of the thing the page is about, not a glyph standing in for it -
    /// `OnboardingPitchArt` has why. The permission screens below keep theirs.
    let art: OnboardingPitchArt
    let reduceMotion: Bool
    let onCreatureGesture: @MainActor (CreatureShowcaseView.Creature, CreatureShowcaseView.Gesture) -> Void
    let titleKey: LocalizedStringKey
    let subtitleKey: LocalizedStringKey
    let primaryKey: LocalizedStringKey
    let primaryID: String
    let step: OnboardingFeature.Step
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding
    let primaryAction: () -> Void

    /// Not `private`: a private stored property would make the memberwise initializer
    /// private too, out of reach of the pager that builds these screens.
    @Environment(\.dynamicTypeSize) var dynamicTypeSize

    var body: some View {
        // At accessibility sizes the pictures are dropped, the watch with them.
        if art.showsWatch && !dynamicTypeSize.isAccessibilitySize {
            // The page with the watch while it fits, and the plain page when it does
            // not: copy pushed past two lines by a larger text size, or the Settings
            // replay on an SE-sized phone. What is measured is the watch at its
            // smallest, so a page that cannot spare that lays out exactly as the
            // other pitch pages do.
            ViewThatFits(in: .vertical) {
                watchPage
                plainPage
            }
        } else {
            plainPage
        }
    }

    /// The page every pitch screen draws, and the widget page's when its watch does
    /// not fit.
    ///
    /// The two spacers split the water left over, which centres the picture and the
    /// copy as one block. A creature picture then draws its creatures higher, centred
    /// in the water between the top of the page and the copy, without moving its place
    /// in the stack, so the copy stays put (`OnboardingPitchArt.creatureLift`).
    private var plainPage: some View {
        VStack(spacing: OnboardingPitchArt.Metrics.pageSpacing) {
            Spacer()

            artView

            copy

            Spacer()

            primaryButton
        }
        .coordinateSpace(.named(OnboardingPitchArt.pageCoordinateSpace))
    }

    /// The widget page with a watch under its copy.
    ///
    /// The picture, the copy and the watch are one block that outranks the water around
    /// it, so the watch takes that water, up to its tallest, and the space above the
    /// picture only gets what the watch cannot use. Inside the block the copy keeps its
    /// full height whatever it is offered, so the headline is never what gives way.
    ///
    /// **The water carries its own minimum rather than a stack gap**, which is what
    /// brought the watch back to the smaller pages. In a stack spaced by `pageSpacing`,
    /// a spacer collapsed to nothing still has a gap on each side, so this page used to
    /// count 48 pt of water that was never there in the smallest height `ViewThatFits`
    /// measures. With the old floor at half the glance's size that came to about 700 pt
    /// on a 375 pt-wide page, where the Settings replay leaves 657 pt.
    var watchPage: some View {
        let spacing = OnboardingPitchArt.Metrics.pageSpacing
        return VStack(spacing: 0) {
            Spacer(minLength: spacing)

            VStack(spacing: spacing) {
                artView

                copy
                    .fixedSize(horizontal: false, vertical: true)

                OnboardingWatchArtView()
            }
            .layoutPriority(1)

            Spacer(minLength: spacing)

            primaryButton
        }
        .coordinateSpace(.named(OnboardingPitchArt.pageCoordinateSpace))
    }

    private var artView: some View {
        OnboardingPitchArtView(
            art: art,
            reduceMotion: reduceMotion,
            onCreatureGesture: onCreatureGesture
        )
    }

    private var primaryButton: some View {
        Button(action: primaryAction) {
            Text(primaryKey, bundle: .module)
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        // Accent-tinted, like every primary control on the paywall. Untinted,
        // a clear capsule takes its colour from the water behind it, and these
        // pages are the app's most CTA-dependent surface - five screens whose
        // whole job is to collect one tap each, on water busy enough to swallow
        // a capsule that carries no colour of its own.
        //
        // **Scoped to the control that moves the page forward, which is the same
        // set that carries the attention pulse.** The two recovery buttons stay
        // clear for the reason they stay unpulsed - see them below.
        .glassButtonStyle(tint: .accentColor)
        .controlSize(.large)
        .accessibilityIdentifier(primaryID)
        .padding(.horizontal, 24)
        .padding(.bottom, 56)
    }

    private var copy: some View {
        VStack(spacing: 12) {
            Text(titleKey, bundle: .module)
                .font(.largeTitle.bold())
                .sceneOverlayForegroundStyle()
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(focusedStep, equals: step)

            Text(subtitleKey, bundle: .module)
                .font(.body)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
    }
}

private struct OnboardingHealthKitScreen: View {

    @Bindable var store: StoreOf<OnboardingFeature>
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "heart.fill")
                .font(.system(size: 96, weight: .regular))
                .foregroundStyle(.pink)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)

            VStack(spacing: 12) {
                Text("Onboarding.HealthKit.Title", bundle: .module)
                    .font(.largeTitle.bold())
                    .sceneOverlayForegroundStyle()
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(focusedStep, equals: .healthKit)

                Text("Onboarding.HealthKit.Subtitle", bundle: .module)
                    .font(.body)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Spacer()

            Group {
                if store.healthKitConnected {
                    // Already granted (e.g. a Settings → Replay run): confirm the
                    // connection and offer a plain Continue instead of a Connect CTA.
                    OnboardingGrantedControls(
                        statusKey: "Onboarding.HealthKit.Connected",
                        continueKey: "Onboarding.Common.Continue",
                        continueID: AccessibilityID.Onboarding.healthKitContinue,
                        action: { store.send(.continueTapped) }
                    )
                } else if store.healthKitAccessBlocked {
                    // Access was decided earlier and steps aren't readable, so the system sheet
                    // won't reappear — the "Continue" request CTA would silently no-op. Explain and
                    // route to the Health app. The foreground refresh updates this screen on return.
                    // (This recovery state is post-request, so a "Not now" here is fine — it isn't a
                    // pre-request message, which is what Guideline 5.1.1(iv) governs.)
                    VStack(spacing: 12) {
                        Text("Onboarding.HealthKit.Disabled", bundle: .module)
                            .font(.subheadline)
                            .sceneOverlayForegroundStyle(secondary: true)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)

                        // Deliberately unpulsed, unlike every forward CTA above. This
                        // one routes out of the app to reverse a permission the user
                        // already declined, and it sits directly over an equally valid
                        // "Not now" - a green "go" ring pointing at it would read as
                        // pressure rather than as a cue. Same reason the paywall pulses
                        // Subscribe and not Restore Purchases.
                        Button {
                            store.send(.openHealthSettingsTapped)
                        } label: {
                            Text("Onboarding.HealthKit.OpenHealth", bundle: .module)
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                        // Stays CLEAR while the forward CTAs are tinted, for the reason it stays
                        // unpulsed: it routes out of the app to reverse a permission the user has
                        // already declined, and it sits directly above an equally valid "Not now".
                        // Giving one of two equally valid choices the accent is pressure, which is
                        // the one thing this flow cannot afford after the 5.1.1(iv) rejection.
                        .glassButtonStyle()
                        .controlSize(.large)
                        .accessibilityIdentifier(AccessibilityID.Onboarding.healthKitOpenHealth)

                        Button {
                            store.send(.skipTapped)
                        } label: {
                            Text("Onboarding.Common.NotNow", bundle: .module)
                                .font(.subheadline)
                        }
                        .buttonStyle(.plain)
                        .sceneOverlayForegroundStyle(secondary: true)
                        .accessibilityIdentifier(AccessibilityID.Onboarding.healthKitSkip)
                    }
                } else {
                    // A single neutral "Continue" that ALWAYS leads to Apple's Health
                    // permission sheet — no "Connect"/"Allow" verb on the button and no
                    // skip/exit affordance on this pre-request message, so the user always
                    // reaches the system request (App Store Review Guideline 5.1.1(iv)).
                    // Declining still happens — in Apple's own sheet ("Don't Allow") — and
                    // the flow reaches notifications on every outcome, so Health stays
                    // optional without an in-app skip. Do NOT re-add a "Not now" button
                    // here: it was the exact thing App Review rejected.
                    //
                    // "Every outcome" includes a throw, and that half is load-bearing
                    // rather than incidental: this is the one screen with no skip, so a
                    // failure that left the user here would leave them with no way forward
                    // at all. It used to, and App Review was the one that found it. A throw
                    // advances on the error alert's dismissal rather than immediately, so
                    // the alert is read against this screen; the tap is still what moves
                    // them on, just via OK instead of the sheet. If that path is ever
                    // narrowed, this button needs a fallback affordance in the same change.
                    Button {
                        store.send(.connectHealthTapped)
                    } label: {
                        if store.isRequestingPermission {
                            ProgressView().frame(maxWidth: .infinity)
                        } else {
                            Text("Onboarding.Common.Continue", bundle: .module)
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .glassButtonStyle(tint: .accentColor)
                    .controlSize(.large)
                    .disabled(store.isRequestingPermission)
                    .accessibilityLabel(Text("Onboarding.Common.Continue", bundle: .module))
                    .accessibilityIdentifier(AccessibilityID.Onboarding.healthKitConnect)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 56)
        }
    }
}

private struct OnboardingNotificationsScreen: View {

    @Bindable var store: StoreOf<OnboardingFeature>
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "bell.badge.fill")
                .font(.system(size: 96, weight: .regular))
                .foregroundStyle(.orange)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)

            VStack(spacing: 12) {
                Text("Onboarding.Notifications.Title", bundle: .module)
                    .font(.largeTitle.bold())
                    .sceneOverlayForegroundStyle()
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(focusedStep, equals: .notifications)

                Text("Onboarding.Notifications.Subtitle", bundle: .module)
                    .font(.body)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Spacer()

            Group {
                switch store.notificationsStatus {
                case .authorized:
                    // Already granted (e.g. a Settings → Replay run): confirm
                    // notifications are on and offer Done instead of an Allow CTA.
                    OnboardingGrantedControls(
                        statusKey: "Onboarding.Notifications.Enabled",
                        continueKey: "Onboarding.Common.Done",
                        continueID: AccessibilityID.Onboarding.notificationsContinue,
                        action: { store.send(.continueTapped) }
                    )

                case .denied:
                    // Previously denied: iOS won't re-show the prompt, so a plain "Allow" would
                    // silently no-op. Explain the state and route to Settings, the only place
                    // to re-enable. The foreground refresh updates this screen on return.
                    VStack(spacing: 12) {
                        Text("Onboarding.Notifications.Disabled", bundle: .module)
                            .font(.subheadline)
                            .sceneOverlayForegroundStyle(secondary: true)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)

                        // Unpulsed, on the same reasoning as the Health screen's
                        // "Open Health" recovery button above.
                        Button {
                            store.send(.openNotificationSettingsTapped)
                        } label: {
                            Text("Onboarding.Notifications.OpenSettings", bundle: .module)
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                        // Stays CLEAR while the forward CTAs are tinted, for the reason it stays
                        // unpulsed: it routes out of the app to reverse a permission the user has
                        // already declined, and it sits directly above an equally valid "Not now".
                        // Giving one of two equally valid choices the accent is pressure, which is
                        // the one thing this flow cannot afford after the 5.1.1(iv) rejection.
                        .glassButtonStyle()
                        .controlSize(.large)
                        .accessibilityIdentifier(AccessibilityID.Onboarding.notificationsOpenSettings)

                        Button {
                            store.send(.skipTapped)
                        } label: {
                            Text("Onboarding.Common.NotNow", bundle: .module)
                                .font(.subheadline)
                        }
                        .buttonStyle(.plain)
                        .sceneOverlayForegroundStyle(secondary: true)
                        .accessibilityIdentifier(AccessibilityID.Onboarding.notificationsSkip)
                    }

                case .notDetermined:
                    VStack(spacing: 12) {
                        Button {
                            store.send(.allowNotificationsTapped)
                        } label: {
                            if store.isRequestingPermission {
                                ProgressView().frame(maxWidth: .infinity)
                            } else {
                                Text("Onboarding.Notifications.Allow", bundle: .module)
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .glassButtonStyle(tint: .accentColor)
                        .controlSize(.large)
                        .disabled(store.isRequestingPermission)
                        .accessibilityLabel(Text("Onboarding.Notifications.Allow", bundle: .module))
                        .accessibilityIdentifier(AccessibilityID.Onboarding.notificationsAllow)

                        Button {
                            store.send(.skipTapped)
                        } label: {
                            Text("Onboarding.Common.NotNow", bundle: .module)
                                .font(.subheadline)
                        }
                        .buttonStyle(.plain)
                        .sceneOverlayForegroundStyle(secondary: true)
                        .accessibilityIdentifier(AccessibilityID.Onboarding.notificationsSkip)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 56)
        }
    }
}

/// The CTA block shown on a permission screen whose access is **already granted** —
/// a green confirmation line plus a single forward button. Replaces the
/// request-permission + "Not now" pair so a replayed tour doesn't prompt for access
/// the user has already given.
private struct OnboardingGrantedControls: View {

    let statusKey: LocalizedStringKey
    let continueKey: LocalizedStringKey
    let continueID: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Label {
                Text(statusKey, bundle: .module)
                    .sceneOverlayForegroundStyle()
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
            .font(.headline)

            Button(action: action) {
                Text(continueKey, bundle: .module)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .glassButtonStyle(tint: .accentColor)
            .controlSize(.large)
            .accessibilityIdentifier(continueID)
        }
    }
}
