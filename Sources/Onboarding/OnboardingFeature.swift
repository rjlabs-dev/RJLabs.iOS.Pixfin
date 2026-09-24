import Analytics
import AppDependencies
import ComposableArchitecture
import CreatureSimulation
import Foundation
import Models
import Progression
import SharedUI
import SwiftUI
import TankBackground
#if canImport(UIKit)
import UIKit
#endif

@Reducer
public struct OnboardingFeature {

    public init() {}

    /// The tour's pages, in order. `pace` is only in the pager once Health has
    /// answered - see `State.showsPacePage`.
    public enum Step: Int, Hashable, CaseIterable, Sendable {
        case concept, surface, depth, healthKit, pace
    }

    public struct OnboardingResult: Hashable, Sendable {
        public let healthKitGranted: Bool

        public init(healthKitGranted: Bool) {
            self.healthKitGranted = healthKitGranted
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
        /// Where page one's betta is in growing up while its steps bar fills. See
        /// `ConceptGrowth`.
        var conceptGrowth: ConceptGrowth = .waiting
        var healthKitConnected: Bool
        /// True when Health access is already decided but steps still aren't readable (i.e. the
        /// Connect sheet won't show — denied, or the rare granted-but-no-data case). Drives the
        /// "Open Health" CTA instead of a Connect button that would silently no-op. Detected on
        /// the appear/foreground probe (Apple hides read-auth, so it can't be read directly —
        /// `requestStatusForAuthorization` reports whether the sheet would appear).
        var healthKitAccessBlocked: Bool
        var isRequestingPermission: Bool
        /// Whether the pace page is in the pager. Set when Health answers - the sheet
        /// resolving, or Continue on an already-connected Health page - and never unset.
        ///
        /// **Not in the pager from the start, because a swipe must not reach it.** The
        /// Health page has no in-app skip (Guideline 5.1.1(iv)), and a page after it
        /// would be the pager's own way round that: swiped to before the request, it
        /// would offer Open Health for an app that Health does not list yet, since an
        /// app appears there only once it has asked. Added once Health has answered, it
        /// can only be reached by answering.
        var showsPacePage: Bool = false
        /// The reader's last week of walking, once read. `nil` until then, and after a
        /// read with nothing honest to say (see `StepPace`). Never reported.
        var stepPace: StepPace?
        /// True while that week is being read: on the way from the Health page, where
        /// the pager waits for it rather than show the page without its numbers, and
        /// on a return from the Health app with Steps turned on.
        var isLoadingPace: Bool = false
        var errorAlert: ErrorAlert.State
        /// Set when a Health request threw, so dismissing the resulting alert completes
        /// the tour. The completion is deferred rather than immediate because the alert has
        /// to be read against the screen the tap happened on: completing first tore the tour
        /// down behind the modal, so the user never saw what they were being told about.
        var advancesAfterErrorAlert: Bool
        /// Shows a close button so the user can dismiss the tour without completing it. True only
        /// in the Settings → Replay context; false on first launch, where onboarding gates app
        /// entry and must be run through (there's deliberately no escape hatch).
        let showsCloseButton: Bool

        public init(showsCloseButton: Bool = false) {
            self.step = .concept
            self.healthKitConnected = false
            self.healthKitAccessBlocked = false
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
        /// user who granted Health access from the Health app sees the screen update on return.
        case refreshPermissionStatus
        /// Result of a permission probe — seeds `healthKitConnected` / `healthKitAccessBlocked`
        /// so a replayed tour reflects already-granted (or blocked) access.
        case permissionStatusResolved(
            healthKitConnected: Bool,
            healthBlocked: Bool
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
        /// Page one's creature is on screen, so its growth can start: sent by the
        /// page's showcase on its scene's first frame, and only the first counts. It
        /// moves nothing itself - the bar holds its starting steps for
        /// `ConceptGrowth.hold`, and every fill after that comes from the growth's own
        /// clock.
        case conceptGrowthBegan
        /// Page one's growth took its next step: the bar starting to climb, reaching
        /// its middle line, setting off again once the stage-up there has played, then
        /// full. Sent by the growth's own clock.
        case conceptGrowthAdvanced
        case nextTapped
        /// Forward without a request. On the Health screen, when access is already
        /// granted, it opens the pace page with no system sheet and without the "skip"
        /// connotation; on the pace page it is Done, and completes the tour.
        case continueTapped
        /// "Not now" beside Open Health - on the Health screen when access was decided
        /// before the tour, and on the pace page when no steps came back. Completes the
        /// tour either way; it is the way past that keeps both from being a lock.
        case skipTapped
        case closeTapped
        case connectHealthTapped
        case healthAuthResponse(Result<Bool, Error>)
        /// The reader's week of steps has been read, on the way to the pace page or on a
        /// return from the Health app while it is up. `stepsReadable` is the Health
        /// answer the read started from; `pace` is `nil` for a read with nothing honest
        /// to say, or no read at all because no steps were readable.
        case paceLoaded(stepsReadable: Bool, pace: StepPace?)
        /// Health access was previously decided, so `requestAuthorization()` can't re-prompt —
        /// open the Health app (the only place to re-enable; iOS Settings has no Health pane).
        /// Sent from the blocked Health screen and from the pace page when no steps came back.
        case openHealthSettingsTapped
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
    @Dependency(\.openURL)              var openURL
    @Dependency(\.continuousClock)      var clock
    @Dependency(\.hapticsService)       var hapticsService
    @Dependency(\.date.now)             var now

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
                // clean first launch the read is not-granted, so the action buttons render
                // as expected. `.refreshPermissionStatus` (on foreground) re-reads so a user
                // who granted access in the Health app sees the screen update on return, which
                // is the whole point of the blocked-state CTA below. Steps use the
                // readable-steps probe, because Apple hides read-auth status.
                //
                // The steps probe stays a Bool here, unlike HealthSync's, Settings' and Stats'.
                // Those can read while the device is locked, where Health's store cannot be
                // opened and a failed read means nothing. This one serves a tour someone is
                // looking at, so the device is unlocked, and if a tour's view ever did load
                // out of sight, the re-read on its first activation replaces the answer.
                return .run { [healthKitService] send in
                    async let stepsReadableTask = healthKitService.hasReadableSteps()
                    async let healthRequestStatusTask = healthKitService.requestStatusForAuthorization()
                    let stepsReadable = await stepsReadableTask
                    let healthRequestStatus = await healthRequestStatusTask
                    // Blocked = the sheet won't show AND steps still aren't readable. `.shouldRequest`
                    // (never asked) keeps the Connect button; readable steps mean we're connected.
                    let healthBlocked = !stepsReadable && healthRequestStatus == .unnecessary
                    await send(.permissionStatusResolved(
                        healthKitConnected: stepsReadable,
                        healthBlocked: healthBlocked
                    ))
                }

            case let .permissionStatusResolved(healthKitConnected, healthBlocked):
                // Only upgrade false → true (never downgrade a grant the user just completed
                // in-session). Blocked only applies while not connected — a readable grant
                // clears it.
                let wasConnected = state.healthKitConnected
                state.healthKitConnected = state.healthKitConnected || healthKitConnected
                state.healthKitAccessBlocked = state.healthKitConnected ? false : healthBlocked
                // Back from the Health app with Steps on while the pace page is up: read
                // the week, so the page trades its Open Health ask for the numbers it
                // promised. The page stays where it is - the reader is already on it.
                guard
                    state.showsPacePage,
                    !wasConnected,
                    state.healthKitConnected,
                    !state.isLoadingPace
                else { return .none }
                state.isLoadingPace = true
                return loadPace(readable: true)

            case .pitchCreatureTouched:
                return .none

            case .conceptGrowthBegan:
                // Once per tour: the betta never grows back down, whichever way the
                // pager is swiped afterwards.
                guard state.conceptGrowth == .waiting else { return .none }
                state.conceptGrowth = .holding
                // Both climbs are sent from here with the bar's animation, so each
                // fills at one pace. The two beats that change the betta move no bar
                // and need none: the bar stops at its middle line for the whole
                // stage-up there, the tank's rule, and only then sets off again.
                return .run { [clock] send in
                    try await clock.sleep(for: ConceptGrowth.hold)
                    await send(.conceptGrowthAdvanced, animation: ConceptGrowth.barAnimation)
                    try await clock.sleep(for: ConceptGrowth.beat)
                    await send(.conceptGrowthAdvanced)
                    try await clock.sleep(for: ConceptGrowth.stageUpHold)
                    await send(.conceptGrowthAdvanced, animation: ConceptGrowth.barAnimation)
                    try await clock.sleep(for: ConceptGrowth.beat)
                    await send(.conceptGrowthAdvanced)
                }

            case .conceptGrowthAdvanced:
                switch state.conceptGrowth {
                case .waiting, .grown:
                    return .none
                case .holding:
                    state.conceptGrowth = .fillingToMiddle
                    return .none
                case .fillingToMiddle:
                    state.conceptGrowth = .growingAtMiddle
                    return .none
                case .growingAtMiddle:
                    state.conceptGrowth = .fillingToFull
                    return .none
                case .fillingToFull:
                    state.conceptGrowth = .grown
                    // One haptic, the tank's own for a stage-up, so the first one
                    // anybody feels is the one their creature will give them. Only for
                    // someone on the page: the growth runs on if they swipe away, and
                    // a buzz for a fish they cannot see explains nothing.
                    guard state.step == .concept else { return .none }
                    return .run { [hapticsService] _ in await hapticsService.stageAdvanced() }
                }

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
                case .healthKit, .pace:
                    break
                }
                return .none

            case .continueTapped:
                switch state.step {
                case .healthKit:
                    // Reached only when access is already granted - a Settings replay, or
                    // a reinstall that kept its grant - so there is no sheet to show and
                    // no request to make. The pace page is next, with the reader's week.
                    // Not while a read or the request is already under way: either one
                    // ends on the pace page by itself.
                    guard !state.isLoadingPace, !state.isRequestingPermission else { return .none }
                    return openPacePage(&state, readable: state.healthKitConnected)
                case .pace:
                    // Done: the pace page is the last page, so this finishes the tour.
                    return .send(.delegate(.completed(state.makeResult())))
                case .concept, .surface, .depth:
                    return .none
                }

            case .skipTapped:
                // "Not now" beside Open Health: on the Health screen in its blocked state,
                // and on the pace page when no steps came back. Neither is the pre-request
                // skip Guideline 5.1.1(iv) forbids - access is already decided by the time
                // either renders - and both finish the tour: the pace page would only ask
                // again, and a way past is what keeps the ask from being a lock.
                switch state.step {
                case .healthKit, .pace:
                    return .send(.delegate(.completed(state.makeResult())))
                case .concept, .surface, .depth:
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
                        // "connected" from whether steps are actually readable - the
                        // one thing Pixfin asks Health for. The request's own return
                        // value is not that answer: Apple reports a sheet that was
                        // shown, not what was allowed in it. This mirrors how
                        // HealthSyncFeature arms the step observer and how
                        // SettingsFeature resolves the Health row.
                        _ = try await healthKitService.requestAuthorization()
                        return await healthKitService.hasReadableSteps()
                    }))
                }

            case .healthAuthResponse(.success(let granted)):
                // Apple's sheet resolving - granted or declined - moves the tour on to the
                // pace page, which shows the reader's week, or asks for Steps with a way
                // past. Declining is still a valid choice and is never punished: the pace
                // page's "Not now" finishes the tour, and the tank says the same thing
                // under its bar later.
                //
                // Nothing this page draws changes yet - not the spinner, not the connected
                // or blocked flags. They move in `paceLoaded`, in the same update that
                // moves the pager, so this page does not swap its buttons in front of the
                // reader in the moment before it slides away.
                return openPacePage(&state, readable: granted)

            case let .paceLoaded(stepsReadable, pace):
                state.isRequestingPermission = false
                state.isLoadingPace = false
                state.stepPace = pace
                if stepsReadable {
                    state.healthKitConnected = true
                    state.healthKitAccessBlocked = false
                } else if !state.healthKitConnected {
                    // Decided now, and not readable, so a return to the Health page offers
                    // the Health app rather than a request that would come straight back
                    // without a sheet - the blocked state's own definition.
                    state.healthKitAccessBlocked = true
                }
                // Only moves the pager if the reader is still on the page the read started
                // from. A return from the Health app reads the week while the pace page is
                // already up, and a reader who swiped back mid-read is not pulled forward.
                if state.step == .healthKit {
                    state.setStep(.pace)
                }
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
                // Moving on is deferred to the alert's dismissal rather than done now.
                // Doing both at once is what shipped first and it read wrong: back when a
                // notifications page followed this one, the alert explaining the failure
                // appeared over *that* screen, so the backdrop and page dots changed behind
                // the modal and the transition the alert was announcing happened where
                // nobody could see it. What the dismissal owes is the completion itself -
                // and the same reasoning holds, since completing first would tear the tour
                // down behind the modal. Acknowledging the message is also the more honest
                // trigger - the user moves on when they have read why, not while they are
                // still reading it.
                //
                // **It skips the pace page, on purpose.** The request never happened, so
                // there is no answer for that page to show, and its Open Health route
                // cannot help where the usual cause is Health being restricted on the
                // device. It is also the path App Review's managed devices take - 18 of
                // their 23 passes on record - so it must go straight to the paywall they
                // are there to review.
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
                // the current step, so an error alert raised anywhere else in the flow - now
                // or added later - dismisses without moving the user. `ErrorAlert` has already
                // cleared its own alert state by the time this runs; all that is left is what
                // the dismissal owes, which is the completion itself rather than a step
                // advance - a failed request has nothing for the pace page to show.
                guard state.advancesAfterErrorAlert else { return .none }
                state.advancesAfterErrorAlert = false
                return .send(.delegate(.completed(state.makeResult())))

            case .openHealthSettingsTapped:
                // Access is already decided, so the sheet won't reappear — send the user to the
                // Health app (iOS Settings has no per-app Health pane). The foreground refresh
                // re-checks readability and clears the blocked state if they grant it and return.
                return .run { [openURL] _ in
                    guard let url = URL(string: "x-apple-health://") else { return }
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
                // that was left: `{ step: health_kit, direction: forward, via: swipe }` IS a
                // depth screen crossed by swipe, and needs no second property to say which
                // step it came from. A swipe past Health's *request* is not expressible at
                // all: the pace page after it is only in the pager once Health has answered
                // (`State.showsPacePage`), so a `{ step: pace, via: swipe }` is always a
                // reader moving back and forth after answering, never one who skipped the
                // question. A tour left on the Health page emits no completion at all,
                // which is its own readable signal.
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
                //
                // Done on the pace page reports nothing of its own: it can only finish the
                // tour, and `onboarding_completed` says so.
                switch state.step {
                case .healthKit:     return [Self.event(.onboardingHealthKitContinued, state: state)]
                case .concept, .surface, .depth, .pace: return []
                }

            case let .permissionStatusResolved(healthKitConnected, _):
                // A recovery: steps readable on a return, after the tour had offered the
                // Health app - which is what `healthKitAccessBlocked` records, whether the
                // blocked Health page offered it or the pace page did. Read pre-base, where
                // the flags still describe the screen the reader left for the Health app.
                // The first probe on load is not one: it has offered nothing yet, so a
                // replay that finds access already on reports no change of mind.
                guard
                    healthKitConnected,
                    state.healthKitAccessBlocked,
                    !state.healthKitConnected
                else { return [] }
                return [Self.event(.onboardingHealthKitRecovered, state: state, [
                    .step: .string(state.step.analyticsName),
                ])]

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

            case .conceptGrowthAdvanced:
                // Read pre-base, where the advance that makes the betta an adult is the
                // one arriving from `fillingToFull`. Only while page one is on screen,
                // which is the whole question: whether anybody is still there for it.
                guard
                    state.conceptGrowth == .fillingToFull,
                    state.step == .concept,
                    let species = OnboardingShowcase.growthSpecies,
                    let adult = OnboardingShowcase.growthStages.last
                else { return [] }
                return [Self.event(.onboardingCreatureGrown, state: state, [
                    .step:               .string(state.step.analyticsName),
                    .speciesId:          .string(species.id),
                    .creatureStage:      .string(adult.id),
                    .creatureStageIndex: .int(species.growthStages.firstIndex(of: adult) ?? 0),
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

            case .skipTapped:
                // `step` because two screens offer this pair now. Neither had fired in
                // production when the pace page arrived, so the property is on every row.
                switch state.step {
                case .healthKit, .pace:
                    return [Self.event(.onboardingHealthKitSkipped, state: state, [
                        .step: .string(state.step.analyticsName),
                    ])]
                case .concept, .surface, .depth:
                    return []
                }

            case .openHealthSettingsTapped:
                return [Self.event(.onboardingHealthKitSettingsOpened, state: state, [
                    .step: .string(state.step.analyticsName),
                ])]

            case let .delegate(.completed(result)):
                // `notifications_granted` went with the notifications page: the tour no
                // longer touches that permission, so reporting it here would describe
                // something onboarding did not do. The walk-reminders schedule asks for
                // it at the point of use, and Settings reports its standing state.
                return [Self.event(.onboardingCompleted, state: state, [
                    .healthKitGranted: .bool(result.healthKitGranted),
                ])]

            default:
                return []
            }
        }
    }

    /// Puts the pace page into the pager and reads the reader's week for it. The pager
    /// moves onto the page when the read comes back (`paceLoaded`), so the page never
    /// arrives without its numbers and then changes under the reader.
    private func openPacePage(_ state: inout State, readable: Bool) -> Effect<Action> {
        state.showsPacePage = true
        state.isLoadingPace = true
        return loadPace(readable: readable)
    }

    /// Reads the week before today and projects it onto the tank the reader starts
    /// next, exactly as the paywall's walking card does, so the two cannot disagree.
    ///
    /// **Always an effect, even with nothing to read.** The page has just been added to
    /// the pager, and answering inline would select it in the same update that inserts
    /// it; the hop gives the pager its new page before it is asked to scroll to it.
    /// With no steps readable there is nothing to read - a denied read returns zeros -
    /// so it answers `nil` without asking Health.
    private func loadPace(readable: Bool) -> Effect<Action> {
        @Shared(.lifetimeTanksStarted) var lifetimeTanksStarted: Int
        let stepsBudget = ProgressionBudgets.stepsBudget(forTankOrdinal: lifetimeTanksStarted + 1)
        let window = StepPace.window(endingBefore: now, calendar: .current)
        return .run { [healthKitService] send in
            guard
                readable,
                let days = try? await healthKitService.dailySteps(from: window.from, to: window.to)
            else {
                await send(.paceLoaded(stepsReadable: readable, pace: nil))
                return
            }
            await send(.paceLoaded(
                stepsReadable: true,
                pace: StepPace(dailyCounts: days, stepsBudget: stepsBudget)
            ))
        }
    }
}

extension OnboardingFeature.State {

    /// What the pace page says, from what is known when it is drawn.
    enum PaceContent: Hashable {
        /// A week came back: the daily average, and how long it would take.
        case numbers(StepPace)
        /// Steps are readable, but the last week holds too little to say anything
        /// honest - a phone that stayed on a desk, or a new one.
        case connected
        /// No steps came back: declined, or granted on a device with none to give.
        /// The page cannot tell those apart, and says so in words that are true of both.
        case noSteps
    }

    /// Mid-read after a return from the Health app, the page keeps its Open Health ask
    /// rather than showing "you're all set" for the moment before the numbers replace
    /// it - one change of copy, not two.
    var paceContent: PaceContent {
        if let stepPace { return .numbers(stepPace) }
        return healthKitConnected && !isLoadingPace ? .connected : .noSteps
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
        case .pace:          "pace"
        }
    }
}

extension OnboardingFeature {

    static let errorTitle = TextState("Onboarding.Error.Title", bundle: .module)
    static let healthKitErrorMessage = TextState("Onboarding.Error.HealthKit", bundle: .module)

    /// Page one's betta growing up while the tank's steps bar fills under it: a
    /// juvenile over a bar at 20,000 of a first tank's 40,000 steps, a sub-adult when
    /// the bar reaches 30,000, an adult when it fills. The bar holds its start for half
    /// a second, climbs for three and a half, and stops at 30,000 on the way while the
    /// betta's stage-up there plays.
    ///
    /// **Three and a half seconds, by product call, and it costs something.** The first
    /// cut took about a second, because across a week of real installs half the people
    /// on this page had left it within 1.5 seconds; on device it grew too fast to
    /// follow, and it went to three seconds and then to three and a half, each from
    /// watching it there. Now each look can be seen and each stage-up plays at the
    /// tank's own pace, but the adult arrives well after the point most people had left
    /// the old, static page - 17 of those 24 within three seconds - so fewer are there
    /// for it, and the stop at the middle line pushes it more than a second later again.
    /// `onboarding_creature_grown` says how many, and whether a page that moves holds
    /// people longer than one that did not.
    ///
    /// **The bar stops at its middle line for the stage-up, the tank's rule.** It used
    /// to set off for 40,000 in the same state change that turned the betta into a
    /// sub-adult, so the stage-up played under a bar that was already moving on, and the
    /// bar was halfway to its next line by the time the new look had faded in. The
    /// tank's bar stops at every line it crosses and waits out the stage-up there, and
    /// this page exists to show the reader that reward first, so it shows it the same
    /// way, for as long as the tank stops (`stageUpHold`).
    ///
    /// **It matches the tank, stage for stage.** The bar starts at 20,000 steps, where
    /// the tank draws the betta as a juvenile, and crosses the tank's two remaining
    /// lines: 30,000, where it turns into a sub-adult, and 40,000, where it matures.
    /// Starting there rather than at nothing is what lets two stage-ups skip nothing -
    /// from an empty bar, two would have jumped over the fry and the sub-adult - and it
    /// opens the page on a fish rather than a see-through larva.
    ///
    /// **It holds its starting steps for a moment before the bar moves.** The first cut
    /// began filling on the scene's first frame, and on device that fill never
    /// animated: the page arrived already reading 30,000 and sat there until the next
    /// beat, so nobody saw where the bar started. The hold lets the page show 20,000
    /// first, and it means every fill is sent from the growth's own clock, the path
    /// that animated all along.
    ///
    /// **Here rather than in the scene, because two things have to move together**: the
    /// bar, which is SwiftUI, and the creature, which is SpriteKit. One clock drives
    /// both - a beat either sets the bar climbing or changes the creature's stage, never
    /// both, and the stage changes on the beat the bar reaches its line - so neither can
    /// run ahead of the other. It starts on the scene's first frame rather than when the
    /// page loads, because on a cold launch the scene can arrive a few hundred
    /// milliseconds late, and a creature that turned up a stage on, over a bar already
    /// past its line, would have skipped the one thing the page is for.
    enum ConceptGrowth: Int, Hashable, Sendable, CaseIterable {
        /// The first look over the bar's starting steps, until the page's creature is on
        /// screen.
        case waiting
        /// On screen, and still at the starting steps for `hold`, so the reader sees
        /// where the bar starts before it moves.
        case holding
        /// The bar filling toward its middle line, under the first look.
        case fillingToMiddle
        /// The bar at its middle line, stopped there for `stageUpHold` while the betta
        /// turns into its middle look.
        case growingAtMiddle
        /// The stage-up at the middle line has played; the rest of the bar fills under
        /// the middle look.
        case fillingToFull
        /// The bar is full and the betta an adult, for good.
        case grown

        /// How long the bar takes to get from one line to the next: the two climbs in
        /// three and a half seconds, not counting the stop between them.
        static let beatSeconds: Double = 1.75

        static var beat: Duration { .seconds(beatSeconds) }

        /// How long the page shows its starting steps before the bar moves: long
        /// enough to read 20,000 as the page settles in, short of feeling like a pause.
        static let holdSeconds: Double = 0.5

        static var hold: Duration { .seconds(holdSeconds) }

        /// The animation that fills the bar across one beat. Linear, so the bar fills at
        /// one steady pace, the way steps arrive.
        static var barAnimation: Animation { .linear(duration: beatSeconds) }

        /// How long each stage-up takes, as a share of the tank's: the tank's own pace,
        /// so the page plays exactly the stage-up the reader's creature will give them.
        /// The flourish runs just under a second, inside the bar's stop at its middle
        /// line, and the adult's sprite swaps in about 5.1 seconds after the bar starts.
        /// It ran at 0.45 while the whole growth had about a second.
        static let stageUpTimeScale: Double = 1

        /// How long the bar stays at its middle line while the betta grows there: the
        /// stage-up at `stageUpTimeScale`, plus the margin the tank's reducer holds past
        /// its own, because the scene starts the flourish a frame after the state that
        /// asks for it. At the tank's pace that is `StageTransition.duration` exactly,
        /// which is how long the tank's bar stops at a line.
        ///
        /// Derived from the flourish's beats rather than written down, so a longer
        /// stage-up cannot have the bar set off under it again.
        static var stageUpHoldSeconds: Double {
            StageTransition.Beat.total * stageUpTimeScale + StageTransition.settleMargin
        }

        static var stageUpHold: Duration { .seconds(stageUpHoldSeconds) }

        /// The steps the bar is heading to in this beat (`OnboardingShowcase.growthSteps`).
        /// The view animates toward it, which is what fills the bar between beats; the
        /// betta changes when the bar arrives, a beat later, and at the middle line the
        /// bar stays there until that change has played.
        var barSteps: Int {
            let steps = OnboardingShowcase.growthSteps
            switch self {
            case .waiting, .holding: return steps[0]
            case .fillingToMiddle, .growingAtMiddle: return steps[1]
            case .fillingToFull, .grown: return steps[2]
            }
        }

        /// Which of the betta's three looks is on screen: 0 the juvenile, 1 the
        /// sub-adult, 2 the adult (`OnboardingShowcase.growthStages`).
        var lookIndex: Int {
            switch self {
            case .waiting, .holding, .fillingToMiddle: 0
            case .growingAtMiddle, .fillingToFull: 1
            case .grown: 2
            }
        }
    }
}

extension OnboardingFeature.State {

    init(startingOn step: OnboardingFeature.Step) {
        self.init()
        self.step = step
        // A tour opened on the pace page has to have it in the pager, or the pager
        // would be selecting a page it does not draw.
        self.showsPacePage = step == .pace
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
        OnboardingFeature.OnboardingResult(healthKitGranted: healthKitConnected)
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

/// The pager itself - four pages, and a fifth, the pace page, once Health has
/// answered - extracted from ``OnboardingView`` so snapshot
/// tests can render it with `reduceMotion: true` and still the water behind it
/// (`accessibilityReduceMotion` is read-only, so the suite can't inject it
/// through the environment). The
/// `showsCloseButton` NavigationStack wrapper stays on `OnboardingView`, which is
/// the only thing this doesn't cover - a toolbar item isn't in a content-view
/// capture anyway.
struct OnboardingScreenContent: View {

    @Bindable var store: StoreOf<OnboardingFeature>

    /// Stills the water backdrop's particle layer and its parallax. Threaded from
    /// ``OnboardingView`` per the codebase's observe-in-view / pass-as-a-value
    /// convention, and on into the pitch pages' creature showcase, where it would
    /// calm a crackling creature's sparks. None has crackled there since the roster
    /// page's electric eel became a dolphin.
    ///
    /// It used to freeze the forward CTAs' attention pulse too. The pulse is gone
    /// from this flow - five screens each ringing their one button read as nagging
    /// rather than guiding - so the backdrop is what it still governs.
    let reduceMotion: Bool

    /// Forces the pace page's iPad wording in snapshots. `nil` reads the real device,
    /// which is what ships - the simulator running the suite must not decide which
    /// string is under test.
    let forcedIsPad: Bool?

    /// Moves VoiceOver focus to the current page's title when the step changes, so
    /// advancing the pager announces the new screen instead of leaving focus behind.
    @AccessibilityFocusState private var focusedStep: OnboardingFeature.Step?

    /// Re-probe permission status when the app returns to the foreground, so a user who
    /// granted access in the Health app (from the blocked Health page, or the pace page)
    /// sees the screen update - on the pace page, into their numbers.
    @Environment(\.scenePhase) private var scenePhase

    /// Spelled out rather than left to the memberwise init: Swift makes that one
    /// `private` when any stored property is, and the two wrappers above are - so
    /// without this the snapshot suite (a different module) couldn't construct it.
    init(store: StoreOf<OnboardingFeature>, reduceMotion: Bool, forcedIsPad: Bool? = nil) {
        self.store = store
        self.reduceMotion = reduceMotion
        self.forcedIsPad = forcedIsPad
    }

    var body: some View {
        // How far the water runs on up past the top of the pages: under the status bar
        // on first launch, under the sheet's toolbar in the Settings replay. The growth
        // page centres its betta between there and its headline, and a page inside the
        // pager cannot see past its own top, so it is read out here.
        GeometryReader { container in
            pager(waterTopInset: container.safeAreaInsets.top)
        }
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

    /// The journey whose scene each onboarding page swims in - `nil` on the
    /// first page, which draws **Still Water** instead.
    ///
    /// **Page one has no journey on purpose.** It is the page that introduces
    /// the creature, and the reader has picked no biome yet, so any journey it
    /// drew would be showing a scene they have not chosen - the same reason the
    /// theme step draws Still Water before a theme is picked. It used to draw
    /// `freshwater-drift`, which additionally made the app's very first screen
    /// the one biome the paid tier is measured against.
    ///
    /// **`flooded-forest` is the odd one among the rest and it is worth knowing
    /// why.** It is the only page that draws light rays (`.canopy`), and the
    /// background suppresses the far-plane depth blob wherever there are rays -
    /// rays and blobs both say "depth", so stacking them reads busy. So
    /// `showsDepthLayer` below is opted into for every page but lands on all but
    /// that one.
    ///
    /// It replaced `river-storm`, which was odd for the opposite reason: a
    /// falling band pins both particle ramps to its own constant, so that page
    /// ignored the `progress: 0` below entirely and showed rain at full pace
    /// through the top third of the screen. Every page now renders the calm
    /// straight-rising field that `progress: 0` describes.
    ///
    /// **The pace page keeps the Health page's water.** It is that page's answer
    /// rather than a new subject, so the water staying put as the pager moves on
    /// says as much, and the dark scene keeps the reader's number in white.
    private func journeyID(for step: OnboardingFeature.Step) -> String? {
        switch step {
        case .concept:       nil
        case .surface:       BundledJourneyRepository.JourneyID.tropicalReefSwim
        case .depth:         BundledJourneyRepository.JourneyID.floodedForest
        case .healthKit,
             .pace:          BundledJourneyRepository.JourneyID.deepSeaDescent
        }
    }

    /// Whether a page's water is bright enough in Light mode to need dark
    /// chrome over it.
    ///
    /// A journey page asks the shared rule by id; page one cannot, because it
    /// has no id - Still Water states its own answer, which is **no**: it is
    /// saturated in both appearances, so the chrome stays white throughout. That
    /// is a live change from the `freshwater-drift` it replaced, which *is* on
    /// the bright list, so page one's text flipped from dark to white with it.
    private func backdropIsBrightInLight(for step: OnboardingFeature.Step) -> Bool {
        guard let id = journeyID(for: step) else { return StillWaterScene.isBrightInLightMode }
        return SceneOverlay.isBrightInLightMode(journeyID: id)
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
        // `showsDepthLayer` draws the same large soft far-plane "bubble" the
        // live tank renders behind its creature - the tank gets it from its
        // creature scene, which onboarding doesn't mount, so we opt the
        // reusable background into the depth layer here to match. It's opted
        // in for every page, but the background suppresses it on the one
        // page with light rays (depth), where the rays are the scene's
        // signature and the blobs would just read busy.
        if let id = journeyID(for: step), let journey = sceneJourney(id) {
            TankBackgroundView(
                journey: journey,
                progress: 0,
                reduceMotion: reduceMotion,
                showsDepthLayer: true
            )
        } else {
            // Page one: the app's "nothing chosen yet" water, at the scene's own
            // progress rather than this pager's 0 - Still Water is not a tank
            // and tracks nothing, so it is composed at one density wherever it
            // is painted. It keeps the depth layer its three siblings have; what
            // changed is the water, not the page's treatment.
            StillWaterBackground(reduceMotion: reduceMotion, showsDepthLayer: true)
        }
    }

    private func pager(waterTopInset: CGFloat) -> some View {
        TabView(selection: $store.step) {
            OnboardingPitchScreen(
                art: .growth,
                reduceMotion: reduceMotion,
                onCreatureGesture: creatureGestureHandler,
                growth: store.conceptGrowth,
                // Starts the growth. Not animated: the bar holds its starting steps
                // first, and the reducer animates every fill from its own clock.
                onGrowthReady: { store.send(.conceptGrowthBegan) },
                waterTopInset: waterTopInset,
                // "Walk more": the promise, as the headline. Half the people on this
                // page leave it within 1.5 seconds, reading little past the headline,
                // and it still stands on its own where the line under it is dropped.
                // The betta growing above says what the walking buys.
                titleKey: "Onboarding.Concept.Title",
                // "With a plan made for you.": the daily step plan, the strongest
                // reason to subscribe. Only a promise here, since nothing has been read
                // from Health yet - the pace page and the paywall show the plan itself.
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

            // Only once Health has answered, so the pager cannot swipe past the
            // request to reach it (`State.showsPacePage`).
            if store.showsPacePage {
                OnboardingPaceScreen(store: store, focusedStep: $focusedStep, forcedIsPad: forcedIsPad)
                    .tag(OnboardingFeature.Step.pace)
            }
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
        // in Light mode over the bright pages (surface → tropical-reef-swim,
        // depth → flooded-forest), white over the dark ones and in Dark mode.
        // Keyed to `store.step` like the background, so it re-tints as the pager
        // swaps scenes - and read through `backdropIsBrightInLight` rather than a
        // journey id, because page one has no journey to ask about.
        .sceneOverlayBackdrop(brightInLightMode: backdropIsBrightInLight(for: store.step))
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
            // Returning from the Health app (e.g. the user turned Steps on there) re-reads
            // permission status so the screen reflects it.
            if newPhase == .active { store.send(.refreshPermissionStatus) }
        }
        .alert($store.scope(\.errorAlert.alert, action: \.errorAlert.alert))
        .onLoad { store.send(.onLoad) }
    }
}

// MARK: - Step subviews

/// Internal rather than private so `OnboardingPitchArtTests` can measure the page with
/// the watch, `watchPage(pictureScale:)`, and the growth page with both its lines,
/// `plainPage(pictureScale:showsSubtitle:)`.
struct OnboardingPitchScreen: View {

    /// A picture of the thing the page is about, not a glyph standing in for it -
    /// `OnboardingPitchArt` has why. The permission screens below keep theirs.
    let art: OnboardingPitchArt
    let reduceMotion: Bool
    let onCreatureGesture: @MainActor (CreatureShowcaseView.Creature, CreatureShowcaseView.Gesture) -> Void
    /// The growth page's betta and bar, which only that page draws.
    var growth: OnboardingFeature.ConceptGrowth = .waiting
    /// Called when the growth page's creature is first on screen, to start it growing.
    var onGrowthReady: @MainActor () -> Void = {}
    /// How far above the top of the page the water begins, which the growth page centres
    /// its betta and bar from (`OnboardingPitchArt.growthLift`). Nothing else reads it.
    var waterTopInset: CGFloat = 0
    let titleKey: LocalizedStringKey
    /// Every pitch page has one. The growth page's is the one that gives way on a page
    /// too short for it (`layout(pictureScale:)`), since its headline, "Walk more", says
    /// what the app does on its own.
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
        // The page's height is what grows its picture on an iPad
        // (`OnboardingPitchArt.Metrics.pictureScale`). Read here, above the page's own
        // layout, so it is the page's whole height, which nothing on the page moves.
        // The reader fills the page and so does everything drawn in it, so on a phone
        // the page lays out exactly as it did without one.
        GeometryReader { page in
            layout(pictureScale: OnboardingPitchArt.Metrics.pictureScale(forPageHeight: page.size.height))
        }
    }

    @ViewBuilder
    private func layout(pictureScale: CGFloat) -> some View {
        // At accessibility sizes the pictures are dropped, the watch with them.
        if art.showsWatch && !dynamicTypeSize.isAccessibilitySize {
            // The page with the watch while it fits, and the plain page when it does
            // not: copy pushed past two lines by a larger text size, or the Settings
            // replay on an SE-sized phone. What is measured is the watch at its
            // smallest, so a page that cannot spare that lays out exactly as the
            // other pitch pages do.
            ViewThatFits(in: .vertical) {
                watchPage(pictureScale: pictureScale)
                plainPage(pictureScale: pictureScale)
            }
        } else if art == .growth && !dynamicTypeSize.isAccessibilitySize {
            // Both lines where the page has room for them, and the headline alone where
            // it has not, rather than a headline squeezed into a truncated line. The
            // headline is the promise, "Walk more", which says what the app does on its
            // own, so it is the plan under it that gives way; the pace page and the
            // paywall show the plan a moment later. Both fit the first launch on every
            // phone, in every language (`OnboardingPitchArtTests`), and by estimate the
            // Settings replay on an SE-sized phone too, the shortest page, since each is
            // a single line in every language. What runs out of room is a larger text
            // size.
            ViewThatFits(in: .vertical) {
                plainPage(pictureScale: pictureScale)
                plainPage(pictureScale: pictureScale, showsSubtitle: false)
            }
        } else {
            plainPage(pictureScale: pictureScale)
        }
    }

    /// The page every pitch screen draws, and the widget page's when its watch does
    /// not fit. Without its subhead only as the growth page's fallback, on a page too
    /// short for both its lines.
    ///
    /// The two spacers split the water left over, which centres the picture and the
    /// copy as one block. A creature picture then draws its creatures higher, centred
    /// in the water between the top of the page and the copy, without moving its place
    /// in the stack, so the copy stays put (`OnboardingPitchArt.creatureLift`).
    func plainPage(pictureScale: CGFloat, showsSubtitle: Bool = true) -> some View {
        VStack(spacing: OnboardingPitchArt.Metrics.pageSpacing) {
            Spacer()

            artView(pictureScale: pictureScale)

            copy(showsSubtitle: showsSubtitle)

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
    func watchPage(pictureScale: CGFloat) -> some View {
        let spacing = OnboardingPitchArt.Metrics.pageSpacing
        return VStack(spacing: 0) {
            Spacer(minLength: spacing)

            VStack(spacing: spacing) {
                artView(pictureScale: pictureScale)

                copy(showsSubtitle: true)
                    .fixedSize(horizontal: false, vertical: true)

                OnboardingWatchArtView()
            }
            .layoutPriority(1)

            Spacer(minLength: spacing)

            primaryButton
        }
        .coordinateSpace(.named(OnboardingPitchArt.pageCoordinateSpace))
    }

    private func artView(pictureScale: CGFloat) -> some View {
        OnboardingPitchArtView(
            art: art,
            pictureScale: pictureScale,
            waterTopInset: waterTopInset,
            reduceMotion: reduceMotion,
            growth: growth,
            onGrowthReady: onGrowthReady,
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
        // **Every forward control in the tour takes it, and so do the two Open
        // Health buttons** - on the blocked Health page and the pace page - since
        // the numbers showed a declined Health is rarely undone. None of them
        // carries the attention pulse; see the blocked Health page's button.
        .glassButtonStyle(tint: .accentColor)
        .controlSize(.large)
        .accessibilityIdentifier(primaryID)
        .padding(.horizontal, OnboardingPitchArt.Metrics.horizontalMargin)
        .padding(.bottom, 56)
    }

    private func copy(showsSubtitle: Bool) -> some View {
        VStack(spacing: 12) {
            Text(titleKey, bundle: .module)
                .font(.largeTitle.bold())
                .sceneOverlayForegroundStyle()
                .multilineTextAlignment(.center)
                .padding(.horizontal, art.headlineMargin)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(focusedStep, equals: step)

            if showsSubtitle {
                Text(subtitleKey, bundle: .module)
                    .font(.body)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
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
                    // connection and offer a plain forward button instead of a Connect CTA.
                    //
                    // "Continue" rather than "Done" now that Health is not the last page:
                    // the pace page follows, with the reader's week on it. It says "Done".
                    OnboardingGrantedControls(
                        statusKey: "Onboarding.HealthKit.Connected",
                        continueKey: "Onboarding.Common.Continue",
                        continueID: AccessibilityID.Onboarding.healthKitContinue,
                        // The request too: a foreground re-probe can report the grant
                        // while Apple's sheet is still answering, and this button must
                        // not start a second read on top of the one that answer starts.
                        isBusy: store.isLoadingPace || store.isRequestingPermission,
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

                        Button {
                            store.send(.openHealthSettingsTapped)
                        } label: {
                            Text("Onboarding.HealthKit.OpenHealth", bundle: .module)
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                        // Tinted, like the pace page's own Open Health. It was kept clear on
                        // the argument that of two equally valid choices the accent is
                        // pressure, with tint to follow only on evidence the route was being
                        // missed. The evidence came: 22 of the first 60 real users finished
                        // the tour without readable steps, and 5 of them ever fixed it. The
                        // choices are not equal for this app - nothing grows without steps -
                        // and "Not now" stays beside it, so this is emphasis rather than a
                        // lock. Still unpulsed: the pulse marks where to begin, and nothing
                        // in the tour carries it.
                        .glassButtonStyle(tint: .accentColor)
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
                    // the tour moves on from every outcome, so Health stays optional without
                    // an in-app skip. Do NOT re-add a "Not now" button here: it was the
                    // exact thing App Review rejected. The sheet resolving leads to the pace
                    // page, which carries the post-request "Not now".
                    //
                    // "Every outcome" includes a throw, and that half is load-bearing
                    // rather than incidental: this is the one screen with no skip, so a
                    // failure that left the user here would leave them with no way forward
                    // at all. It used to, and App Review was the one that found it. A throw
                    // advances on the error alert's dismissal rather than immediately, so
                    // the alert is read against this screen; the tap is still what moves
                    // them on, just via OK instead of the sheet. If that path is ever
                    // narrowed, this button needs a fallback affordance in the same change.
                    //
                    // The spinner holds through the read of the reader's week, after the
                    // sheet has answered, so the button cannot be tapped again while the
                    // pace page is on its way.
                    let isBusy = store.isRequestingPermission || store.isLoadingPace
                    Button {
                        store.send(.connectHealthTapped)
                    } label: {
                        if isBusy {
                            ProgressView().frame(maxWidth: .infinity)
                        } else {
                            Text("Onboarding.Common.Continue", bundle: .module)
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .glassButtonStyle(tint: .accentColor)
                    .controlSize(.large)
                    .disabled(isBusy)
                    .accessibilityLabel(Text("Onboarding.Common.Continue", bundle: .module))
                    .accessibilityIdentifier(AccessibilityID.Onboarding.healthKitConnect)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 56)
        }
    }
}


/// The CTA block shown on the Health screen when access is **already granted** —
/// a green confirmation line plus a single forward button. Replaces the
/// request-permission + "Not now" pair so a replayed tour doesn't prompt for access
/// the user has already given.
private struct OnboardingGrantedControls: View {

    let statusKey: LocalizedStringKey
    let continueKey: LocalizedStringKey
    let continueID: String
    /// While the reader's week is read on the way to the pace page. The label stays
    /// underneath the spinner, so VoiceOver and XCUITest keep a named button.
    var isBusy: Bool = false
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
                    .opacity(isBusy ? 0 : 1)
                    .overlay {
                        if isBusy { ProgressView() }
                    }
            }
            .glassButtonStyle(tint: .accentColor)
            .controlSize(.large)
            .disabled(isBusy)
            .accessibilityIdentifier(continueID)
        }
    }
}
