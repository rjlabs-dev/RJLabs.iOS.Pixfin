//
//  AppFeature.swift
//  Pixfin
//
//  Created by Rokas on 28/04/2026.
//

import Analytics
import AppDependencies
import ComposableArchitecture
import Diver
import Gallery
import HealthSync
// `DayKey`, for the day the plan started.
import Models
import Paywall
import Progress
#if DEBUG
// `ProgressionBudgets`, for the budget the DEBUG section's "Finish the tank" walks a tank to.
import Progression
#endif
import WhatsNew
import SharedUI
import Settings
import SwiftUI
import Tank

@Reducer
public struct AppFeature {

    @CasePathable
    public enum Tab: Hashable, Sendable {
        case tank
        case progress
        case gallery
        case settings
    }

    @ObservableState
    public struct State: Equatable {
        var tank: TankNavigationStackFeature.State = .init()
        var progress: ProgressFeature.State = .init()
        var gallery: GalleryListNavigationStackFeature.State = .init()
        var settings: SettingsFeature.State = .init()
        var healthSync: HealthSyncFeature.State = .init()
        var watchSync: WatchSyncFeature.State = .init()
        var cloudSync: CloudSyncFeature.State = .init()
        var selectedTab: Tab = .tank
        /// Tabs whose root view has already loaded and announced its own screen.
        ///
        /// A tab root announces itself from `.onLoad`, which fires on its first appearance.
        /// A switch to a tab for the *first* time therefore has two announcers - that
        /// `.onLoad` and `tabAppeared` - and shipped as a duplicate `$screen` pair 1ms apart
        /// on 2.1.2. Every later switch has only one, because `.onLoad` never fires again.
        ///
        /// Seeded with `.tank` because that is the tab on screen at launch, so its root has
        /// already announced by the time any switch can happen.
        var loadedTabs: Set<Tab> = [.tank]
        /// Guards `onLoad` to a single run per process. Both the app delegate's
        /// `.launch` (which runs on every launch, including one that connects no
        /// scene at all) and the view's `.onLoad` (whenever the app screen's view
        /// loads, post-onboarding included) funnel through `onLoad`; this collapses
        /// the two into one run.
        var didRunLaunch = false
        /// Whether the scene has been active at least once since this state was
        /// created - once per process in practice, since the state is rebuilt only
        /// when onboarding hands over to the app, which happens in the foreground.
        ///
        /// This, and not the app screen loading, is what says someone is looking.
        /// A HealthKit step delivery or a message from the watch relaunches a
        /// terminated app in the background, and SwiftUI connects the scene and
        /// loads the views anyway, so a view's load fires with nobody there. The
        /// What's New decision waits on this, and so does the widget-adoption query.
        var hasBeenActive = false
        /// The scene has been in the background since it was last active, which is
        /// what makes the next activation a *return* - from the Health app or iOS
        /// Settings, or the first open of a process launched in the background -
        /// and so the moment to re-probe permission state.
        ///
        /// Kept as the phase itself rather than inferred from an active/inactive
        /// Bool. That Bool could not tell a launch activating (inactive → active,
        /// which must not re-probe, since the launch probe has just run) from a
        /// process launched out of sight (background → active, which must), and it
        /// relied on SwiftUI delivering an intermediate `.inactive` on the way to
        /// `.active` - a transition it is free to coalesce, which would have left
        /// the first real open of a background launch looking like no return at
        /// all. A Control Center pull-down only ever reaches `.inactive`, so it
        /// re-probes nothing either.
        var backgroundedSinceActive = false
        /// The app screen's view has loaded - which is not the same as anyone
        /// seeing it; see `hasBeenActive`.
        var appScreenLoaded = false
        /// The What's New decision has been taken this process, whichever way it
        /// went. The recorded version would stop a second presentation on its own;
        /// this makes the decision a single step rather than a check repeated on
        /// every activation. Not taken while the hard gate holds it (`decideWhatsNew`).
        var whatsNewDecided = false
        /// The beat before a What's New decision the hard gate held is taken has
        /// started, so asking after every action starts it once
        /// (`scheduleHeldWhatsNewIfDue`).
        var isWhatsNewScheduled = false
        /// The newest changelog version the reader has been shown. Read here to
        /// decide whether an update earned the auto-presented sheet, and written
        /// when it does; Settings owns the other half (its row badge, and the
        /// manual entry point).
        @Shared(.lastSeenChangelogVersion) var lastSeenChangelogVersion: String
        /// Whether the changelog is auto-presented over the tabs, and the
        /// boundary it marks against - snapshotted before the record advances,
        /// or the sheet would open with every marker already cleared. Same two
        /// fields, and the same order, as the Settings row's manual path.
        var whatsNewPresented = false
        var whatsNewSeenUpTo = ""
        /// CloudSync has reported the launch restore answered: every single-value slice a
        /// new tank writes has come back from the cloud or been found absent there. The
        /// tour's hand-off waits on it (`payTourHandOffIfDue`).
        var launchRestoreFinished = false
        /// The day the reader's walking plan started, which the Progress tab measures the
        /// plan from. Seated here, once, when the launch restore answers without having
        /// brought one back (`seatPlanStartIfNeeded`), and never written again.
        @Shared(.planStartedOn) var planStartedOn: DayKey?

        public init() {}

        /// Before the first request starts, a nil forecast is still unresolved. After a
        /// completed attempt it can mean unavailable weather, which must let the app open.
        var isWaitingForLaunchWeather: Bool {
            tank.tank.phase == .active
                && tank.tank.isWeatherWanted
                && tank.tank.forecast == nil
                && (tank.tank.weatherRequestSequence == 0 || tank.tank.weatherRequestID != nil)
        }

        /// Whether the app is on screen: it has been active, and has not been in the
        /// background since. A Control Center pull-down or a notification over the app still
        /// counts, since neither leaves it.
        var isInFront: Bool {
            hasBeenActive && !backgroundedSinceActive
        }

        /// Decides whether the hard paywall covers the app, letting an unfinished
        /// tank past without one. The policy lives in `PremiumGate` and is
        /// applied in exactly one place - see
        /// `TankNavigationStackFeature.State.evaluateHardGate(_:)`.
        public mutating func evaluateHardGate(_ reason: PaywallEntryPoint) {
            tank.evaluateHardGate(reason)
        }

        public func hardGateDiagnostic(selectedTab: Tab? = nil) -> AnalyticsCommand? {
            guard let decision = tank.lastGateDecision else { return nil }
            var properties = decision.analyticsProperties
            properties[.selectedTab] = .string(String(describing: selectedTab ?? self.selectedTab))
            return .track(.init(id: .paywallGateDecision, properties: properties))
        }
    }

    /// The scene's phase, as `AppView` observes it. A local mirror of SwiftUI's rather than that
    /// type itself, so the action stays `Sendable` and a test can say `.background` without a
    /// SwiftUI scene.
    public enum ScenePhase: Equatable, Sendable {
        case active
        case inactive
        case background

        init(_ phase: SwiftUI.ScenePhase) {
            switch phase {
            case .active:     self = .active
            case .background: self = .background
            // `.inactive`, and any phase a later SDK adds: neither on screen nor
            // known to be away, which is the one reading that triggers nothing.
            default:          self = .inactive
            }
        }
    }

    public enum Action: BindableAction {
        case binding(BindingAction<State>)
        case onLoad
        /// The app screen's view loaded, as opposed to the process merely
        /// starting. Sent by `AppView` alongside `.onLoad`.
        ///
        /// Distinct from `.onLoad` because that one is also dispatched by the
        /// app delegate, which runs on every launch, including one that connects
        /// no scene at all. But a view loading is not someone looking at it
        /// either: a background relaunch connects the scene and loads this view
        /// with nobody there. So the What's New decision needs this AND an
        /// activation, in either order (`hasBeenActive`). Deciding on the load
        /// alone would set a flag nobody can see and record the changelog as read
        /// against it, and the first launch after an update is often exactly such
        /// a relaunch - in a sample of 48 background launches, 38 were followed by
        /// another without the app ever being opened - so most people would never
        /// have seen the sheet the update was meant to show them.
        case appScreenAppeared
        /// The changelog sheet opened by itself, carrying the version it was
        /// opened *from*.
        ///
        /// A follow-up action rather than analytics read off the action that
        /// took the decision - `.appScreenAppeared`, an activation, or the end of
        /// the beat after the hard gate cleared (`.whatsNewDue`) - because
        /// the analytics closure runs before the base reducer: at that point the
        /// decision has not been taken and the recorded version has not moved,
        /// so nothing there can say whether a sheet appeared. Same reason
        /// `screenReappeared` exists on `SettingsFeature`.
        case whatsNewAutoPresented(from: String)
        /// The beat after the hard gate cleared has passed, so a What's New decision the
        /// gate held can be taken (`scheduleHeldWhatsNewIfDue`).
        case whatsNewDue
        /// The scene's phase changed, observed by the root view - including the phase it
        /// appeared in. App-level rather than per tab because the readers of permission
        /// state live on different tabs, and a tab that is not selected cannot be relied
        /// on to observe the phase for itself.
        case scenePhaseChanged(ScenePhase)
        /// A tab became the visible one, so the screen it shows must announce itself again.
        ///
        /// Sent rather than derived, because the analytics closure runs *before* the base
        /// reducer: on the raw binding action `selectedTab` still holds the tab being left.
        /// Re-entering as its own action means the switch has already been applied by the
        /// time anything reads it, which is also what lets the payload be trusted.
        case tabAppeared(Tab)
        case tank(TankNavigationStackFeature.Action)
        case progress(ProgressFeature.Action)
        case gallery(GalleryListNavigationStackFeature.Action)
        case settings(SettingsFeature.Action)
        case healthSync(HealthSyncFeature.Action)
        case watchSync(WatchSyncFeature.Action)
        case cloudSync(CloudSyncFeature.Action)
        case widgetConfigsLoaded([WidgetFamilyKind])
        case openURL(URL)
        case homeScreenGiftRequested
        case widgetOpened(WidgetFamilyKind)
        /// The user tapped one of Pixfin's notifications. Delivered by
        /// `NotificationPresenter`'s delegate callback, which is the only place
        /// iOS reports a tap at all.
        case notificationOpened(PushNotificationKind)
        /// An App Store offer code was redeemed for one of the plans, wherever it was
        /// entered. Delivered by the StoreKit transaction listener through
        /// `OfferCodeRedemption.redemptions`. Reported, not acted on: the entitlement it
        /// grants is published by the listener itself, and every screen gating on it
        /// reads that.
        case offerCodeRedeemed(OfferCodeRedemption)
        /// The launch entitlement reconcile has answered. Forwarded by `RootFeature`,
        /// which runs the reconcile from process start so the answer can land while
        /// onboarding is still on screen, and only forwards it once this screen is up.
        case entitlementReconciled
        /// The tour's hand-off has waited `tourHandOffRestoreWait` for the launch restore,
        /// and the restore has still not answered. Sent by the wait `payTourHandOffIfDue`
        /// starts.
        case tourHandOffWaitElapsed
    }

    public init() {}

    @Dependency(\.widgetInfoService)   var widgetInfoService
    // Only for the encyclopedia's "use this look" hop: the Tank tab resolves
    // its own morph roster on load, and a user who launched onto the Gallery
    // tab has never triggered that - so the hop re-derives it rather than
    // trusting a possibly-empty array.
    @Dependency(\.variantRepository)   var variantRepository
    // For how long the tour's hand-off waits on the launch restore, and for the beat
    // before a What's New the hard gate held goes up.
    @Dependency(\.continuousClock)     var clock
    // Only for the day the plan's start is seated on.
    @Dependency(\.date.now)            var now
    #if DEBUG
    // Only for Settings' DEBUG section, which keeps the development build's HealthKit mock
    // holding the steps it hands the tank.
    @Dependency(\.healthKitService)    var healthKitService
    @Dependency(\.journeyRepository)   var journeyRepository
    @Dependency(\.speciesRepository)   var speciesRepository
    #endif

    private enum CancelID: Hashable {
        /// The tour's hand-off waiting on the launch restore. Cancelled when the restore
        /// answers and the hand-off is paid.
        case tourHandOffWait
    }

    /// How long the tour's hand-off waits on the launch restore before letting go.
    ///
    /// The restore is an account check and three record fetches, so a second or two on a
    /// working network - and unanswered, it is the tab showing water with nothing on it. Past
    /// this the reader is better off on the theme step, choosing again, than looking at
    /// that; and letting go is the safe way to give up, since starting the tank anyway could
    /// put it over a returning subscriber's own before theirs came back.
    static let tourHandOffRestoreWait: Duration = .seconds(6)

    /// Pays the tour's hand-off if the launch restore has answered, and otherwise waits for it.
    ///
    /// Owed at the tour's end to its reader, whom the gate lets through with no paywall to start
    /// their companion's tank - paid for, or a free one (`TankNavigationStackFeature.State.tourHandOff`).
    /// A new tank writes three slices the launch restore fills only while they are empty, so
    /// paying first would stop a returning subscriber's tank, days active and tank count ever
    /// coming back, and mirror the new ones over them - which is why it waits on the restore
    /// rather than going at once.
    ///
    /// Asked at every moment one half can arrive: launch coordination (`.onLoad`), since the
    /// tour's own handover owes it before this screen exists and the restore starts there; the
    /// entitlement answer, since a held gate owes it on settling; and the restore reporting.
    private func payTourHandOffIfDue(state: inout State) -> Effect<Action> {
        guard state.tank.owesTourHandOff else { return .none }
        guard state.launchRestoreFinished else {
            return .run { [clock] send in
                try await clock.sleep(for: Self.tourHandOffRestoreWait)
                await send(.tourHandOffWaitElapsed)
            }
            .cancellable(id: CancelID.tourHandOffWait, cancelInFlight: true)
        }
        return .merge(
            .cancel(id: CancelID.tourHandOffWait),
            .send(.tank(.tourHandOffDue))
        )
    }

    /// Seats the day the reader's plan started, if nothing has: today.
    ///
    /// Only once the launch restore has answered, because the restore fills a slice only
    /// while it is empty - so a start seated first would stop a reinstall's own start ever
    /// coming back, and then mirror today over it. And never over one already there: the
    /// plan started once, and every launch after the first finds it set. A new reader's is
    /// the day the tour showed them their plan, since the tour hands over to this screen and
    /// the restore answers moments later; a reader who installed before there was a start to
    /// keep gets the first launch of the build that keeps one.
    ///
    /// A day and never a number: the plan's goal on that day is worked out again from Health
    /// whenever it is asked, because the plan's numbers are read, shown and dropped.
    private func seatPlanStartIfNeeded(state: inout State) {
        guard state.planStartedOn == nil else { return }
        let today = DayKey(now, calendar: .current)
        state.$planStartedOn.withLock { $0 = today }
    }

    /// How long after the hard gate clears a What's New decision it held is taken: long enough
    /// for the paywall's cover to finish coming down.
    static let whatsNewAfterGateDelay: Duration = .seconds(1.5)

    /// Takes the once-per-process What's New decision, if both halves of it are in: the app
    /// screen has loaded, and the scene has been active. They arrive in either order - a
    /// normal launch usually activates first, a background relaunch loads its screen hours
    /// before anyone opens it - so both call sites ask, and whichever comes second decides.
    /// A sheet that is owed also waits for the hard gate to clear, and is decided a beat after
    /// it does (`scheduleHeldWhatsNewIfDue`).
    ///
    /// A process that loads out of sight and is never opened decides nothing and records
    /// nothing, which is the point: recording is what spends the update. Nor does one whose
    /// gate never clears.
    private static func decideWhatsNew(state: inout State) -> Effect<Action> {
        guard state.appScreenLoaded, state.hasBeenActive, !state.whatsNewDecided,
              !state.isWaitingForLaunchWeather else {
            return .none
        }

        // A hotfix earns the Settings badge, not an interruption, so this asks the
        // stricter question than the badge does. And a suppressed hotfix deliberately
        // does NOT record: leaving the version alone is what lets its entry keep
        // badging, and what makes the next feature release present *both* of them.
        guard Changelog.hasUnseenFeatureRelease(since: state.lastSeenChangelogVersion) else {
            state.whatsNewDecided = true
            return .none
        }

        // Not while the hard gate is held or up, and left undecided, so nothing is recorded.
        // The paywall's cover is presented from the Tank tab's stack and this sheet over the
        // tabs, and nothing in the app orders the two. In the order a gate still held for
        // StoreKit at the activation would produce - this sheet first, the paywall settling
        // over it seconds later - the sheet loses: measured on the iOS 26.5 and 27.0
        // simulators, the cover went up and SwiftUI took the sheet down under it, writing
        // `whatsNewPresented` back to false. This is where the version is recorded, so that is
        // the update spent after a few seconds on screen. Asked for together, as a paywall
        // seated before any view exists would be, which one shows was not measured, and
        // holding the sheet means it never has to be.
        guard !state.tank.isHardGateHeldOrUp else { return .none }
        state.whatsNewDecided = true

        // Snapshot, then record - the order the marker depends on.
        let openedFrom = state.lastSeenChangelogVersion
        state.whatsNewSeenUpTo = openedFrom
        state.$lastSeenChangelogVersion.withLock { $0 = Changelog.latestVersion }
        state.whatsNewPresented = true
        return .send(.whatsNewAutoPresented(from: openedFrom))
    }

    /// Starts the beat before a What's New decision the hard gate held is taken, once the
    /// gate is clear and the app is in front.
    ///
    /// Asked after every action, the way the tank asks its cheer and its diving buddy, so it
    /// needs no hook on each way the gate clears: a purchase, a restore or a redeemed code
    /// taking the paywall down, StoreKit's answer settling a held gate with none, a restored
    /// running tank letting its owner past. A decision still due here can only be one the gate
    /// held, since the two moments that take it take it at once when the gate is clear.
    ///
    /// A beat rather than at once, because the paywall's cover is still on its way down when
    /// its state clears, and a sheet asked for then is the same collision the other way round.
    /// `whatsNewDue` asks again when the beat ends.
    private func scheduleHeldWhatsNewIfDue(state: inout State) -> Effect<Action> {
        guard
            state.appScreenLoaded,
            !state.whatsNewDecided,
            !state.isWhatsNewScheduled,
            state.isInFront,
            !state.isWaitingForLaunchWeather,
            !state.tank.isHardGateHeldOrUp
        else { return .none }
        state.isWhatsNewScheduled = true
        return .run { [clock] send in
            try await clock.sleep(for: Self.whatsNewAfterGateDelay)
            await send(.whatsNewDue)
        }
    }

    /// Brings the Tank tab forward while the hard gate's paywall is up, and has the tab it leaves
    /// close its sheets.
    ///
    /// The cover is the Tank tab's - `TankNavigationStack` presents it - and SwiftUI presents a
    /// tab's modal only while that tab is the one selected. Seated with another tab showing, it
    /// waits there, unseen, until the reader next selects the Tank tab, and the other three stay
    /// open to somebody the gate has just stopped. A held gate settling does that, for a reader
    /// who moved on in the seconds StoreKit took to answer. Asked after every action, the way the
    /// What's New hold is, so no later way of shutting the gate can do it again.
    ///
    /// Only the tab being left can have a sheet up, since a sheet covers the tab bar. It closes
    /// them through its own reducer (`hardGateShut`), quietly, rather than leaving them to
    /// SwiftUI, which closes a sheet itself to make room for the cover but writes its binding
    /// back after the cover has appeared - and Settings answers that write by announcing itself,
    /// which would stamp `$screen_name` `settings` over the paywall. A share sheet, which no
    /// reducer holds, the cover takes down as it goes up.
    ///
    /// No `tabAppeared`: the Tank tab is not revealed, the paywall is, and it announces itself.
    private static func bringTankTabForwardIfGateShut(state: inout State) -> Effect<Action> {
        guard state.tank.tank.paywall != nil, state.selectedTab != .tank else { return .none }
        let left = state.selectedTab
        state.selectedTab = .tank
        switch left {
        case .settings:       return .send(.settings(.hardGateShut))
        case .progress:       return .send(.progress(.hardGateShut))
        case .tank, .gallery: return .none
        }
    }

    /// Asks every reader of permission state to read it again: HealthSync re-probes steps
    /// access, which re-arms the step observer and, through `healthAccessChanged`, updates the
    /// tank's connect prompt; Settings re-reads its rows, which cover notifications as well;
    /// and the Progress tab re-reads its steps - asking again only where its connect prompt is
    /// up, and reading its recent days again in place where steps are readable, since a
    /// return from the background is usually a return from a walk.
    ///
    /// Nothing in the system reports a permission changing under a running process, so this
    /// is sent from the two moments one can: a return from the background, and the onboarding
    /// replay closing. One helper for both, so the two can never re-read different things.
    ///
    /// The Progress tab is asked whichever tab is showing. When it was a sheet on the tank, the
    /// tank forwarded its own foreground signal to it, and only a presented sheet was ever
    /// reached; the replay closing reached nothing.
    private static func reprobePermissions() -> Effect<Action> {
        .merge(
            .send(.healthSync(.refreshAccess)),
            .send(.settings(.refreshStatus)),
            .send(.tank(.tank(.refreshWeather))),
            .send(.progress(.refreshStepsAccess))
        )
    }

    #if DEBUG
    /// Hands `tank` `steps` as its step count, for Settings' DEBUG section, by the path an
    /// observer delivery takes: into HealthSync, which writes the shared count, reloads the
    /// widget and tells the tank. So the tank takes it the way it takes a real walk - held while
    /// nobody is looking at it, and travelled to, stage-ups and all, when somebody comes back.
    ///
    /// The development build's HealthKit mock is made to agree first, as the steps walked since
    /// the tank started. Every read HealthSync makes re-derives from the mock, so a count it
    /// disagreed with would be read straight back over the one delivered - on the next return
    /// to the foreground at the latest. Only when the mock is the service in use: it is in the
    /// app, and never in a test, where its steps would be state shared by the whole process.
    ///
    /// Access is asked again afterwards, because the mock answers it from whether it holds any
    /// steps: a tank that had none so far starts reading as connected, which arms the observer
    /// and draws today's walk under the bar.
    private func deliverDebugSteps(_ steps: Int, to tank: Tank) -> Effect<Action> {
        .concatenate(
            .run { [healthKitService, start = tank.startedAt] _ in
                guard healthKitService is MockHealthKitService else { return }
                MockHealthKitService.setSteps(steps, since: start)
            },
            .send(.healthSync(.stepCountReceived(steps))),
            .send(.healthSync(.refreshAccess))
        )
    }
    #endif

    public var body: some ReducerOf<Self> {
        core
        // The hard gate seats and takes down its paywall from the navigation stack and from
        // here, outside the tank's own reducer, so the tank cannot see its cover change: this
        // asks it to re-decide its sound, which goes quiet under a full-screen paywall.
        .onChange(of: \.tank.tank.isUnderFullScreenCover) { _, _ in
            Reduce { _, _ in .send(.tank(.tank(.ambientAudioReevaluate))) }
        }
        .analyticsTransitions { before, after, _ in
            let changed = before.tank.lastGateDecision != after.tank.lastGateDecision
            let requestedCover = before.tank.tank.paywall == nil && after.tank.tank.paywall != nil
            guard changed || requestedCover,
                  let command = after.hardGateDiagnostic(selectedTab: before.selectedTab)
            else { return [] }
            return [command]
        }
    }

    @ReducerBuilder<State, Action>
    private var core: some ReducerOf<Self> {
        // Switching tabs reveals a screen, and nothing else announces it.
        //
        // A tab's root announces itself from `.onLoad`, which is `@State`-backed and so
        // fires once per view identity - and `TabView` keeps every tab alive, so only
        // the *first* visit to a tab ever announced it. Every later visit left
        // `$screen_name` reading whichever tab the user came from, which is how Settings
        // events came to arrive stamped `gallery` and `tank`.
        //
        // **Only when the selection changed, which is what `onChange` is here for.** A tap on
        // the tab already selected writes that same tab back through the binding - measured
        // on the iOS 26.5 and 27.0 simulators - and TCA sends every binding write, so a
        // re-tap announced the tab again: a second `screen(settings)` and `settings_viewed`
        // with nothing changed on screen. What a re-tap does change reports itself. Over a
        // pushed screen it pops the stack to its root, a few milliseconds *after* the
        // selection write, and the stack's own pop reveal reports the root as tapping back
        // does - where this announced the screen being popped first. At a root it scrolls to
        // the top, which is neither a new screen nor, on Progress, a new visit.
        //
        // On the binding alone rather than the whole body: the routes that switch tabs from a
        // reducer - a widget or notification tap, the Gallery's hops, the hard gate - decide
        // for themselves whether their switch announces. The binding has been applied by the
        // time this runs, so the payload is the destination rather than the origin.
        BindingReducer()
            .onChange(of: \.selectedTab) { _, state in
                .send(.tabAppeared(state.selectedTab))
            }
        Scope(\.tank, action: \.tank, TankNavigationStackFeature.init)
        Scope(\.progress, action: \.progress, ProgressFeature.init)
        Scope(\.gallery, action: \.gallery, GalleryListNavigationStackFeature.init)
        Scope(\.settings, action: \.settings, SettingsFeature.init)
        Scope(\.healthSync, action: \.healthSync, HealthSyncFeature.init)
        Scope(\.watchSync, action: \.watchSync, WatchSyncFeature.init)
        Scope(\.cloudSync, action: \.cloudSync, CloudSyncFeature.init)
        Reduce { state, action in
            switch action {

            case .appScreenAppeared:
                state.appScreenLoaded = true
                return Self.decideWhatsNew(state: &state)

            case .whatsNewAutoPresented:
                // Reported, not acted on - see the analytics closure.
                return .none

            // Asked again rather than trusted from when the beat began, as the tank's widget
            // how-to is: a trip to the background puts it off until the next action finds the
            // app in front, and a gate back up holds the decision again.
            case .whatsNewDue:
                state.isWhatsNewScheduled = false
                guard state.isInFront else { return .none }
                return Self.decideWhatsNew(state: &state)

            case .onLoad:
                // Idempotent: launch coordination runs once per process. The app
                // delegate's `.launch` arms it on every launch - background ones
                // included, and one that connects no scene at all - and the view's
                // `.onLoad` arms it when the app screen loads, which is the path
                // after onboarding. The guard collapses the two into a single run.
                //
                // Nothing here may assume anyone is looking; see `hasBeenActive`.
                // The widget-adoption query used to run here, and a launch nobody
                // opened reported it all the same - it moved to the first activation.
                guard !state.didRunLaunch else { return .none }
                state.didRunLaunch = true
                // The gate, before anything else this launch does. Held until
                // StoreKit answers if it has to be, and settled below.
                state.evaluateHardGate(.launchGate)
                // The tour's hand-off, when the tour's own handover owed one before this
                // screen existed. The restore it waits on starts just below, so this starts
                // the wait; the restore's answer pays it.
                let tourHandOff = payTourHandOffIfDue(state: &state)
                return .merge(
                    tourHandOff,
                    .send(.healthSync(.start)),
                    .send(.watchSync(.start)),
                    .send(.cloudSync(.start)),
                    // Notification taps, for the lifetime of the process. The
                    // stream is created and buffered at type-load rather than
                    // here, because a tap is frequently what launched the app —
                    // so it is delivered before this subscription exists, and
                    // would otherwise be dropped exactly when it matters most.
                    .run { send in
                        for await kind in NotificationPresenter.openedNotifications {
                            await send(.notificationOpened(kind))
                        }
                    },
                    // Offer-code redemptions, for the lifetime of the process. Buffered
                    // the same way as the taps above: a code redeemed in the App Store
                    // while the app was closed is handed to the transaction listener as
                    // soon as the process starts, which on a fresh install is while
                    // onboarding is still on screen and this screen does not exist.
                    .run { send in
                        for await redemption in OfferCodeRedemption.redemptions {
                            await send(.offerCodeRedeemed(redemption))
                        }
                    }
                    // The StoreKit entitlement reconcile is not in this list, and
                    // used to be. It runs from `RootFeature.launch` instead, on every
                    // launch including one that opens onto onboarding: from here it
                    // could only start once the tour had already handed over, which
                    // is where the onboarding offer is decided.
                    //
                    // A morph reconcile used to sit here too, picking unfinished
                    // colour-morph transactions off `Transaction.unfinished`. The
                    // morph is free to anyone who can open the app, so there is no
                    // transaction to pick up.
                )

            case let .scenePhaseChanged(phase):
                // The tank hears the phase from here, every change and the one the view
                // appears in, rather than watching `scenePhase` itself. With two views each
                // sending on the same phase change, SwiftUI delivered the tank's while the
                // root store was still processing this one, a re-entrant send TCA warns
                // about. Its state is always there, so a tank seated mid-session already
                // knows the phase when its view is built, and the `.onLoad` that reads it
                // still runs after this has been delivered.
                let tankForeground: Effect<Action> = .send(.tank(.tank(.foregroundChanged(phase == .active))))
                switch phase {
                case .inactive:
                    // A launch on its way to active, or Control Center over the app.
                    // Neither leaves the app, so neither is a return.
                    return tankForeground

                case .background:
                    state.backgroundedSinceActive = true
                    // A weather request suspended here would time out on the return and
                    // fail a fetch that was fine; the return re-probes and starts a fresh one.
                    return .merge(tankForeground, .send(.tank(.tank(.appBackgrounded))))

                case .active:
                    let returned = state.backgroundedSinceActive
                    let isFirstActivation = !state.hasBeenActive
                    state.backgroundedSinceActive = false
                    state.hasBeenActive = true

                    // Coming back from the Health app (or iOS Settings) is how a
                    // permission changes while the process is alive, bar one - the
                    // onboarding replay, which asks in-app and is handled on its own
                    // below - and nothing in the system tells the app when it happens,
                    // so the return is the moment to ask again. `reprobePermissions`
                    // says what gets re-read.
                    //
                    // The first open of a process launched in the background is a
                    // return too, and the one that needs it most: its launch probe ran
                    // with nobody looking, sometimes on a locked device whose Health store
                    // could not be read. A normal launch never reaches the background,
                    // so its own inactive → active hop does not double the launch probe.
                    //
                    // A return is also where a *walk* lands. The step observer reports
                    // when HealthKit writes a batch of samples - minutes apart at best,
                    // and capped at hourly while the app is away - so without a read of
                    // its own the bar keeps showing what it showed before the user left.
                    // Deduped downstream: a return with no new steps sends nothing on.
                    let onReturn: Effect<Action> = returned
                        ? .merge(
                            Self.reprobePermissions(),
                            .send(.healthSync(.refreshSteps))
                        )
                        : .none
                    guard isFirstActivation else { return .merge(tankForeground, onReturn) }

                    // Once per process, now that someone is looking. Sequenced ahead of
                    // the merge: it takes `&state`, which the merge must not overlap.
                    let whatsNew = Self.decideWhatsNew(state: &state)
                    return .merge(
                        tankForeground,
                        onReturn,
                        whatsNew,
                        // Widget adoption, asked at the first activation rather than at
                        // launch. Asked at launch, a background relaunch nobody opened
                        // reported it all the same: 238 of a fortnight's 299
                        // `widget_active` came from exactly those. It also keeps the
                        // WidgetCenter call out of a launch that may never be looked at.
                        .run { [widgetInfoService] send in
                            await send(.widgetConfigsLoaded(widgetInfoService.installedFamilies()))
                        }
                    )
                }

            // Sent by the `onChange` on `BindingReducer` above, on a switch the user made, and
            // by the reducer routes that switch tabs themselves.
            case let .tabAppeared(tab):
                // Recorded *after* the analytics closure has read it, which is what makes
                // the first-visit suppression below work without any ordering of its own.
                let firstVisit = state.loadedTabs.insert(tab).inserted
                // The tab's own view event re-fires alongside the screen, so the two count
                // the same thing. Left to itself, `$screen` counts tab visits while
                // `tank_viewed` and friends count app launches - `.onLoad` is `@State`-backed
                // and a tab view is never destroyed - and two denominators for one tab is a
                // trap, especially for `tank_viewed`, which every tank-tab rate divides by.
                //
                // Suppressed on a first visit for the same reason the screen is: the root's
                // own `.onLoad` is reporting it at this very moment.
                guard !firstVisit else { return .none }
                // Which destination came back is the stack's to decide, not this reducer's:
                // a tab keeps its navigation stack while it is away, so returning to one
                // mid-flow reveals a pushed screen rather than the root, and only the stack
                // can see which. `tabReappeared` on each stack routes it, the same walk
                // `revealedScreen` does for the `$screen` announced above.
                //
                // **Whether the pushed screen then re-reports itself is a per-stack answer,
                // and the two stacks give different ones.** The Gallery's destinations are
                // browse surfaces - a roster appearing again really is a roster appearing
                // again - so they re-report, and before that `screen: gallery_species_roster`
                // outran `gallery_species_roster_viewed` by exactly the tab switches. The
                // Tank's four are the steps of a linear funnel, where re-reporting a step
                // the user never left would inflate every rate measured against it, so that
                // stack announces the screen and stops. Progress and Settings have no
                // screen-bearing destinations, so each is always itself - and Progress also
                // reads its recent days again, since the reader has probably walked while away.
                switch tab {
                case .tank:     return .send(.tank(.tabReappeared))
                case .progress: return .send(.progress(.tabReappeared))
                case .gallery:  return .send(.gallery(.tabReappeared))
                case .settings: return .send(.settings(.tabReappeared))
                }

            // Widget adoption: families fetched once per process, at the first
            // activation; the `.analytics` modifier records `widget_active` from the
            // result.
            case .widgetConfigsLoaded:
                return .none

            // StoreKit has answered, so a gate evaluation held for the answer can
            // be decided. Unlike the offer this replaced, it is never *dropped*
            // for having waited: the old one bowed out if the user had moved on,
            // because an offer that interrupts is worse than one not made, and a
            // door has the opposite rule.
            case .entitlementReconciled:
                state.tank.settleHardGate()
                // A paywall already up, decided from the saved entitlement before StoreKit
                // answered, comes down for a reader StoreKit says pays.
                if let outcome = state.tank.paywallOutcomeOwed {
                    return .send(.tank(.tank(.paywall(.presented(.delegate(.subscribed(outcome)))))))
                }
                // A held gate settled at the tour's end owes the tour's hand-off, which this
                // pays or starts waiting for.
                return payTourHandOffIfDue(state: &state)

            // Every slice a new tank writes has come back from the cloud or been found
            // absent there, so the tour's hand-off can start its tank without beating it -
            // and the plan's start, restored or not, can be seated.
            case .cloudSync(.delegate(.launchRestoreFinished)):
                state.launchRestoreFinished = true
                seatPlanStartIfNeeded(state: &state)
                return payTourHandOffIfDue(state: &state)

            // The restore has not answered in time, so the hand-off is let go rather than
            // paid - see `tourHandOffRestoreWait`. A restore that answered first has already
            // paid it, and this finds nothing owed.
            case .tourHandOffWaitElapsed:
                guard !state.launchRestoreFinished else { return .none }
                state.tank.forgoTourHandOff()
                return .none

            // Widget tap-through: a `.widgetURL` deep link opened the app. Parse
            // the family; if it's ours, surface the Home/Tank tab (where the
            // widget's content lives) and let `.analytics` record `widget_opened`.
            case let .openURL(url):
                guard let family = WidgetDeepLink.family(from: url) else { return .none }
                return .send(.widgetOpened(family))

            case .homeScreenGiftRequested:
                guard state.tank.presentHomeScreenGift() else { return .none }
                state.selectedTab = .tank
                state.whatsNewPresented = false
                // Explicitly load a replacement for an already-presented gate as well.
                // PaywallFeature deduplicates this with its view's onLoad.
                return .send(.tank(.tank(.paywall(.presented(.onLoad)))))

            // Every tapped notification lands on the tank. A walk reminder is the one habit
            // prompt the app sends, and the Home tab is where the day's walk is drawn.
            // Surfacing it mirrors the widget tap-through; `.analytics` records
            // `push_opened`.
            //
            // The trial reminder goes there too. The subscription it mentions is managed in
            // Apple's own settings, which its copy names, and no screen in the app manages
            // it; the tank is where the other half of its choice - keep walking - is made.
            case .notificationOpened:
                let switched = state.selectedTab != .tank
                state.selectedTab = .tank
                // Guarded: a cold launch from the tap already starts on Tank and the freshly
                // loaded view announces itself, so an unguarded send would double-count it.
                return switched ? .send(.tabAppeared(.tank)) : .none

            case .widgetOpened:
                let switched = state.selectedTab != .tank
                state.selectedTab = .tank
                return switched ? .send(.tabAppeared(.tank)) : .none

            // Reported, not acted on - see the analytics closure. The listener that
            // reports it has already published the entitlement the code granted.
            case .offerCodeRedeemed:
                return .none

            // Gallery → Tank: "Raise this one next" on a browsed species.
            // Cross-tab routing is AppFeature's job - the Gallery only
            // announces the intent, because it cannot start a tank - while what
            // a pre-seeded flow looks like belongs to the Tank stack, so this
            // hands the species over and lets `openNewTankFlow` decide. Per the
            // parent-to-child rule that is a `mutating` helper, not a poke at
            // `state.tank.path`.
            //
            // The helper is a no-op while a tank is in flight (mid-tank
            // abandonment is forbidden), so the tab still switches and the user
            // lands on the tank they already have - which is the honest answer
            // to "raise this next" in that state. It also puts the hard paywall
            // up instead of the flow for a non-subscriber, which is the same
            // rule the two Tank CTAs meet and the reason it lives in the helper
            // rather than beside them.
            case let .gallery(.delegate(.raiseSpeciesRequested(species))):
                let switched = state.selectedTab != .tank
                let depthBefore = state.tank.path.count
                state.selectedTab = .tank
                state.tank.openNewTankFlow(preferredSpecies: species)
                // Only announce when the flow did *not* open. A freshly pushed picker
                // announces itself on its own load, so sending here as well would double
                // count it - but when the helper no-ops (a tank is already in flight) the
                // user lands on the tank they have, and nothing else would say so.
                let pushed = state.tank.path.count != depthBefore
                return switched && !pushed ? .send(.tabAppeared(.tank)) : .none

            // Gallery → Tank: the empty Memories segment's "Add a memory". The camera belongs to
            // the tank, so the tab switches and the tank's own memory flow starts, under the
            // same rules as its camera button (`openMemory`). Refused (no running tank, or
            // something already up over it), it is only a tab switch. Announced only when
            // nothing opened, as the morph hop below: the tank is under the camera until it
            // closes, and that reveal announces it.
            case .gallery(.delegate(.addMemoryRequested)):
                let switched = state.selectedTab != .tank
                state.selectedTab = .tank
                let opened = state.tank.openMemory()
                return switched && !opened ? .send(.tabAppeared(.tank)) : .none

            // Gallery → Tank: "Use this look" on a browsed colour morph.
            //
            // Same shape as the raise hop above and for the same reasons: the
            // Gallery announces the intent because it cannot open the offer
            // sheet (Tank owns it, so a purchase outlives the screen that
            // started it), and what the Tank tab looks like on arrival belongs
            // to the Tank stack, so the helper decides.
            //
            // The helper is a no-op unless a tank of that species is still
            // running and can still draw the variety, so the tab switches
            // either way and the user lands on the tank they have - which is
            // the honest answer when the creature finished between the tap and
            // this line. Announced only when nothing opened, exactly as above:
            // a presented sheet announces itself.
            case let .gallery(.delegate(.wearMorphRequested(species, variantID))):
                let switched = state.selectedTab != .tank
                state.selectedTab = .tank
                let opened = state.tank.openMorph(
                    species: species,
                    variantID: variantID,
                    using: variantRepository
                )
                return switched && !opened ? .send(.tabAppeared(.tank)) : .none

            // Tank-completion broadcast → refresh the Gallery's roster.
            //
            // This hook used to return `.none`, on the belief that the Gallery
            // "auto-mirrors via @Shared(.galleryRecords)". It does not: that
            // feature reads the slice through `galleryRepository` once and holds
            // the result, so nothing invalidated the snapshot and a creature
            // archived mid-session was missing from the grid - and from every
            // count `gallery_viewed` reported - until the app was relaunched. A
            // device log showed `records_count: 0` on every gallery open after a
            // tank had demonstrably archived.
            //
            // It belongs here rather than in either feature because it is a
            // cross-TAB signal and `AppFeature` is the only reducer that can see
            // both sides of it - the same shape as the HealthSync forwards above.
            // Asking on the completion rather than waiting for the user to arrive
            // is what keeps the Gallery's own arrival report honest: its counts
            // are read before its reload lands, so the roster has to already be
            // current by then.
            case .tank(.tank(.delegate(.tankCompleted))):
                return .send(.gallery(.gallery(.rosterRefreshRequested)))

            // New tank created → re-anchor HealthSync's step observer at the
            // new tank's startedAt so steps count per-tank (not the previous
            // tank's window).
            case .tank(.tank(.delegate(.tankStarted))):
                return .send(.healthSync(.reanchor))

            // CloudKit restored the active tank on a fresh install / new device.
            // It's seated *after* HealthSync's launch auth ran (when there was no
            // tank, so the observer stayed unarmed) — re-anchor now at the
            // restored tank's startedAt so steps count per-tank instead of
            // leaking the whole device-lifetime total.
            //
            // Progression re-syncs first, as a *restore* rather than a plain launch.
            // Its crossing memory was armed at launch against no tank at all, and the
            // step count is still this device's - zero on a fresh install - so the
            // re-anchored observer's first delivery would otherwise replay every stage
            // the restored creature had already reached as a fresh advance: a flourish
            // and a haptic for growth the user watched happen on their other device.
            // `.restoredFromCloud` marks that delivery as the restore catching up.
            case .cloudSync(.restoredCurrentTank):
                // The gate is re-decided against the restored tank. The launch
                // evaluation ran before this landed, so a reinstalling user whose
                // tank is still running was behind the paywall until now -
                // `evaluateHardGate` lets the running tank past and takes the
                // paywall back down. Ordered ahead of the progression re-sync only
                // because it is state-only and cannot be interleaved with the
                // effects below.
                state.evaluateHardGate(.launchGate)
                return .concatenate(
                    .send(.tank(.tank(.progression(.restoredFromCloud)))),
                    .send(.healthSync(.reanchor))
                )

            // HealthSync → Tank: a new lifetime step count (HealthKit observer
            // tick, foreground or background) re-evaluates per-tank progression,
            // so the creature grows as the user walks and the tank completes the
            // moment the bar fills, on screen or not. The per-tank delta + segment
            // math lives in ProgressionFeature, which reads the same @Shared
            // lifetime step counter HealthSync just wrote.
            //
            // HealthSync → Progress, while that tab is the one on screen: the reader is
            // walking with it open, so it reads the days that moved. A tab out of sight, or
            // an app in the background, reads them on the return that brings it back - which
            // is also why a delivery to a backgrounded app asks it for nothing.
            case .healthSync(.delegate(.stepsUpdated)):
                let progression: Effect<Action> = .send(.tank(.tank(.progression(.stepsChanged))))
                guard state.selectedTab == .progress, state.isInFront else { return progression }
                return .merge(progression, .send(.progress(.stepsDelivered)))

            // Settings → HealthSync + Settings: the onboarding replay closed.
            //
            // The replay is the one place after launch that can put Apple's own permission
            // sheets up, and it presents them over the app - so a grant made there never
            // produces the return from the background that re-probes in `scenePhaseChanged`.
            // Without this, someone who swiped past the Health page on their first run and
            // connected it through the replay kept an unarmed step observer, a connect prompt
            // on the tank and "Not connected" in Settings until the app next left the
            // foreground. Same re-read as the return, from the other moment it is owed.
            case .settings(.delegate(.onboardingReplayClosed)):
                return Self.reprobePermissions()

            // Settings → HealthSync + Settings: the Apple Health row put up Apple's Health
            // sheet. It is presented over the app, as the replay's is, so the same re-read.
            case .settings(.delegate(.healthAccessRequested)):
                return Self.reprobePermissions()

            // Weather switched on in Settings: the tank fetches now, not at the next return.
            case .settings(.delegate(.weatherTurnedOn)):
                return .send(.tank(.tank(.refreshWeather)))

            // HealthSync owns the steps-read probe; the two surfaces that have
            // something to say about it are fed from here rather than probing
            // again, so they cannot disagree with the observer or each other.
            //
            // The tank one is load-bearing rather than cosmetic: steps are the
            // only thing that grows a creature or completes a tank, so with no
            // access a tank never moves, and a bar pinned at 0 looks exactly like
            // a tank whose owner hasn't walked yet. Without the prompt that is
            // silent and permanent.
            //
            // The tank's push returns an effect, and it is run rather than dropped: it is the
            // connect prompt's impression when this answer is what puts the prompt in front of
            // someone, which nothing else can report - the tank's own view event went out
            // before the probe landed.
            case let .healthSync(.delegate(.healthAccessChanged(canReadSteps))):
                state.settings.reduce(stepsAccessible: canReadSteps)
                return state.tank.tank.reduce(canReadSteps: canReadSteps)
                    .map { .tank(.tank($0)) }

            #if DEBUG
            // Settings' DEBUG section, which exists only in development builds. Settings can
            // reach neither the tank nor its step count, so its rows arrive here as
            // requests - cross-tab work, which is this reducer's.

            case .settings(.delegate(.debugWeatherChanged)):
                return .merge(
                    .send(.tank(.tank(.debugWeatherChanged))),
                    .send(.settings(.refreshStatus))
                )

            case let .settings(.delegate(.debugJourneyRequested(id))):
                guard let tank = state.tank.tank.currentTank, !tank.isCompleted,
                      let journey = journeyRepository.journey(id: id) else { return .none }
                if journey.theme == tank.companionSpecies.theme {
                    return .send(.tank(.tank(.debugJourneySelected(id))))
                }
                guard let species = speciesRepository.species(in: journey.theme).first else { return .none }
                let reset = state.tank.debugSelectCreature(id: species.id, journeyID: journey.id)
                    .map { Action.tank(.tank($0)) }
                return .concatenate(reset, .send(.healthSync(.reanchor)))

            case let .settings(.delegate(.debugCreatureRequested(id))):
                guard let tank = state.tank.tank.currentTank,
                      tank.companionSpecies.id != id else { return .none }
                let reset = state.tank.debugSelectCreature(id: id).map { Action.tank(.tank($0)) }
                return .concatenate(reset, .send(.healthSync(.reanchor)))

            // Back to the tank's first day. Nothing is taken off the mock: it counts only what
            // was walked after a tank started, and the reset tank starts now, so the observer
            // HealthSync re-anchors on it reads no steps - while the day keeps the walk it had,
            // as it would for a real new tank.
            case .settings(.delegate(.debugResetTankRequested)):
                guard state.tank.tank.currentTank != nil else { return .none }
                let reset = state.tank.debugResetTank().map { Action.tank(.tank($0)) }
                return .concatenate(reset, .send(.healthSync(.reanchor)))

            case let .settings(.delegate(.debugAddStepsRequested(steps))):
                guard let tank = state.tank.tank.currentTank, !tank.isCompleted else { return .none }
                return deliverDebugSteps(state.tank.tank.lifetimeSteps + steps, to: tank)

            // To the end of the budget, which the tank takes as it takes any delivery that
            // fills its bar: it completes. Never below the count it already has, since a
            // delivery that moved the count back would draw the creature younger.
            case .settings(.delegate(.debugFinishTankRequested)):
                guard let tank = state.tank.tank.currentTank, !tank.isCompleted else { return .none }
                let budget = tank.tankStartStepsSnapshot
                    + ProgressionBudgets.stepsBudget(forTankOrdinal: tank.tankOrdinal)
                return deliverDebugSteps(max(budget, state.tank.tank.lifetimeSteps), to: tank)
            #endif

            default:
                return .none
            }
        }
        .analytics { state, action in
            // `state.tank.tank.creatureContext` is what the user is coming back
            // TO, and both re-entry events below carry it: a widget tap and a
            // push tap are the same question asked of two surfaces - which
            // creature, how grown, in which scene - and the answer only means
            // something against the tank view event, which reports the identical
            // payload. The widget in particular draws the creature, its steps bar
            // and a "Day N · stage" caption, so "does tap-through rise as the
            // creature nears mature" is the whole glanceable-joy question, and
            // `family` alone cannot answer it.
            //
            // Read inside each case rather than hoisted above the switch: this
            // closure runs for EVERY action in the app (every tab feature is
            // composed into this reducer), and building the payload on every one
            // of them to serve two would be pure waste.
            switch action {
            // Fires only where the sheet actually opened: the reducer sends this
            // follow-up from the presenting branch alone, so it counts
            // interruptions rather than launches. `from_version` is the update
            // that earned it; the version moved *to* is the build itself, which
            // every event already carries.
            case let .whatsNewAutoPresented(fromVersion):
                return [.track(.init(
                    id: .whatsNewAutoPresented,
                    properties: [.fromVersion: .string(fromVersion)]
                ))]

            case let .widgetConfigsLoaded(families):
                guard !families.isEmpty else { return [] }
                // Adoption, not engagement: this is which families are
                // installed, so it takes no creature context.
                return [.track(.init(
                    id: .widgetActive,
                    properties: [
                        .widgetCount: .int(families.count),
                        .widgetFamilies: .string(
                            families.map(\.rawValue).sorted().joined(separator: ",")
                        ),
                    ]
                ))]

            case let .widgetOpened(family):
                var properties = state.tank.tank.creatureContext
                properties[.family] = .string(family.rawValue)
                return [.track(.init(id: .widgetOpened, properties: properties))]

            // The re-engagement half of the reminders loop: the schedule says a
            // push was queued, and this says it brought someone back.
            //
            // The creature context earns its place because a reminder can land at
            // any point in a tank, so "do reminders get opened when the creature
            // is close to advancing" is a real question. `push_kind` tells the walk
            // reminders from the trial reminder, the one other kind the app queues.
            case let .notificationOpened(kind):
                var properties = state.tank.tank.creatureContext
                properties[.pushKind] = .string(kind.rawValue)
                return [.track(.init(id: .pushOpened, properties: properties))]

            // The only event that sees a code redeemed outside the app - in the App Store
            // or through a redemption link - and the canonical count of redemptions
            // wherever they happened. `offer_id` is how campaigns are told apart; absent
            // rather than blank when StoreKit carried none, so a missing name does not
            // read as a campaign of its own.
            case let .offerCodeRedeemed(redemption):
                var properties: [AnalyticsParameterId: AnalyticsValue] = [
                    .plan: .string(redemption.plan.rawValue),
                ]
                if let offerID = redemption.offerID {
                    properties[.offerId] = .string(offerID)
                }
                return [.track(.init(id: .offerCodeRedeemed, properties: properties))]

            // The revealed screen is the tab's own current one, not its root: a tab keeps
            // its navigation stack while it is away, so returning to one mid-flow reveals
            // the pushed picker or roster. Progress pushes nothing, and Settings pushes only
            // legal documents, which announce nothing - so each is always itself.
            case let .tabAppeared(tab):
                // Silent on a tab's first appearance: its root is loading right now and
                // announces itself, so announcing here too would double count it. The set is
                // still pre-base at this point - the reducer inserts after this runs - so a
                // first visit reads as absent and every later one as present.
                guard state.loadedTabs.contains(tab) else { return [] }
                let screen: AnalyticsScreen = switch tab {
                case .tank:     state.tank.currentScreen
                case .progress: .progress
                case .gallery:  state.gallery.currentScreen
                case .settings: .settings
                }
                return [.screen(screen)]

            default:
                return []
            }
        }
        // After every reducer above, so it sees the paywall whichever of them seated it: the
        // gate's cover goes up only over the Tank tab, so the gate brings that tab forward.
        Reduce { state, _ in
            Self.bringTankTabForwardIfGateShut(state: &state)
        }
        // Last, so it reads the gate as every reducer above has left it: a What's New the
        // hard gate held starts its beat on whichever action clears the gate.
        Reduce { state, _ in
            scheduleHeldWhatsNewIfDue(state: &state)
        }
    }
}

public struct AppView: View {

    @Bindable var store: StoreOf<AppFeature>
    @State private var hasRevealedApp = false

    private var showsLaunchScreen: Bool {
        !hasRevealedApp && store.isWaitingForLaunchWeather
    }

    /// Forwarded as `.scenePhaseChanged` so a return from the Health app (or iOS
    /// Settings) re-probes permission state, and so the reducer can tell a view that
    /// loaded in front of someone from one a background relaunch built - the root is the
    /// one view that is always on screen, whichever tab the user left from.
    @Environment(\.scenePhase) private var scenePhase

    public init(store: StoreOf<AppFeature>) {
        self.store = store
    }

    public var body: some View {
        TabView(selection: $store.selectedTab) {
            TankNavigationStack(
                store: store.scope(\.tank, action: \.tank)
            )
            .tabItem {
                Label {
                    Text("AppRoot.Tab.Tank", bundle: .module)
                } icon: {
                    Image(systemName: "fish")
                }
                .accessibilityIdentifier(AccessibilityID.Tab.tank)
            }
            .tag(AppFeature.Tab.tank)

            // Second in the bar, beside the tank it reports on. It was a sheet behind an
            // unlabelled chart pill on the tank, which few people ever found.
            ProgressTabView(
                store: store.scope(\.progress, action: \.progress)
            )
            .tabItem {
                Label {
                    Text("AppRoot.Tab.Progress", bundle: .module)
                } icon: {
                    Image(systemName: "chart.bar")
                }
                .accessibilityIdentifier(AccessibilityID.Tab.progress)
            }
            .tag(AppFeature.Tab.progress)

            GalleryListNavigationStack(
                store: store.scope(\.gallery, action: \.gallery)
            )
            .tabItem {
                Label {
                    Text("AppRoot.Tab.Gallery", bundle: .module)
                } icon: {
                    Image(systemName: "square.grid.2x2")
                }
                .accessibilityIdentifier(AccessibilityID.Tab.gallery)
            }
            .tag(AppFeature.Tab.gallery)

            SettingsView(
                store: store.scope(\.settings, action: \.settings)
            )
            .tabItem {
                Label {
                    Text("AppRoot.Tab.Settings", bundle: .module)
                } icon: {
                    Image(systemName: "gearshape")
                }
                .accessibilityIdentifier(AccessibilityID.Tab.settings)
            }
            .tag(AppFeature.Tab.settings)
        }
        // Over the tabs rather than inside one: it is not about any one of them,
        // and it has to be able to open whichever tab the user was last on.
        .environment(\.pixfinTankExternallyCovered, store.whatsNewPresented || showsLaunchScreen)
        // Keep the tabs mounted so TankView can start its weather request behind the
        // opaque launch screen. Only the first reveal waits; later refreshes stay in place.
        .allowsHitTesting(!showsLaunchScreen)
        .accessibilityHidden(showsLaunchScreen)
        .overlay {
            if showsLaunchScreen {
                PixfinLaunchView()
            }
        }
        .statusBarHidden(showsLaunchScreen)
        .onChange(of: showsLaunchScreen, initial: true) { _, isShowing in
            if !isShowing { hasRevealedApp = true }
        }
        .sheet(isPresented: $store.whatsNewPresented) {
            NavigationStack {
                WhatsNewView(seenUpTo: store.whatsNewSeenUpTo)
                    // The screen itself carries no close affordance - pushed
                    // from Settings it gets the system back chevron, and a
                    // second exit beside that is the two-back-buttons trap. So
                    // the sheet presenter supplies one, which is where the
                    // convention puts it.
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(role: .close) { store.whatsNewPresented = false }
                                .accessibilityIdentifier(AccessibilityID.WhatsNew.close)
                        }
                    }
            }
            // iPad: full-page card instead of the small default sheet (iPhone
            // unaffected). On the presenter rather than in WhatsNewView, because
            // Settings pushes that view too, and a pushed screen has no sheet to size.
            .presentationSizing(.page)
        }
        // `initial: true`, so the phase the view appears in is delivered too. Without it a
        // view built by a background relaunch reported nothing until the phase next
        // changed, so the reducer could not tell that load from one somebody saw, and the
        // first real open re-probed only if SwiftUI happened to deliver an `.inactive` on
        // the way to `.active`.
        .onChange(of: scenePhase, initial: true) { _, phase in
            store.send(.scenePhaseChanged(AppFeature.ScenePhase(phase)))
        }
        .onLoad {
            store.send(.onLoad)
            // Separate from `.onLoad`, which the app delegate also dispatches, even for
            // a launch that connects no scene. This one means the app screen exists; the
            // reducer still waits for an activation before presenting anything on it,
            // because a background relaunch loads this view with nobody looking.
            store.send(.appScreenAppeared)
        }
    }
}
